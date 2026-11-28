#!/usr/bin/env python3
"""Run the installer test in a new, retained Multipass VM."""

import errno
import os
import re
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path
from uuid import uuid4

ROOT = Path(__file__).resolve().parents[2]
CLOUD_INIT = ROOT / "script" / "vm-test" / "cloud-init.yaml"
GUEST_WORKDIR = "/home/ubuntu/.dotfiles-vm-test"
GUEST_ARCHIVE = f"{GUEST_WORKDIR}/checkout.tar"
GUEST_CHECKOUT = "/home/ubuntu/.dotfiles"
GUEST_TEST = f"{GUEST_CHECKOUT}/script/vm-test/guest-test.sh"

# These checks deliberately err on the side of not copying credentials. They
# cannot identify secrets stored under arbitrary names or embedded in source.
PRIVATE_NAMES = {
    ".aws",
    ".azure",
    ".cache",
    ".docker",
    ".git",
    ".gnupg",
    ".kube",
    ".local",
    ".multipass",
    ".ssh",
    ".terraform",
    ".vagrant",
    ".venv",
    "__pycache__",
    "node_modules",
    "venv",
    ".bash_history",
    ".zsh_history",
    ".python_history",
    ".viminfo",
    ".lesshst",
    ".envrc",
    ".git-credentials",
    ".htpasswd",
    ".my.cnf",
    ".netrc",
    "_netrc",
    ".npmrc",
    ".pgpass",
    ".pypirc",
    "kubeconfig",
}
PRIVATE_SUFFIXES = (".key", ".pem", ".p8", ".p12", ".pfx", ".jks", ".keystore", ".tfstate")
PRIVATE_WORD = re.compile(
    r"(?:^|[._-])(?:secrets?|credentials?|passwords?|passphrases?|tokens?|api[._-]?keys?|private[._-]?keys?)(?:$|[._-])"
)
SSH_KEYS = ("id_rsa", "id_dsa", "id_ecdsa", "id_ed25519")


def private_path(parts):
    for part in parts:
        name = part.casefold()
        if (
            name in PRIVATE_NAMES
            or name.startswith(".env")
            or name == "env"
            or name.endswith((".env", ".envrc"))
            or any(marker in name for marker in (".env.", ".env-", ".env_"))
            or name.endswith(PRIVATE_SUFFIXES)
            or PRIVATE_WORD.search(name)
            or any(name == key or name.startswith(key + ".") for key in SSH_KEYS)
        ):
            return True
    return any(
        parts[i].casefold() == ".config" and parts[i + 1].casefold() in {"gcloud", "gh"} for i in range(len(parts) - 1)
    )


def git_files(root):
    """List working-tree paths and indexed modes without reading file contents."""
    env = os.environ.copy()
    for variable in ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_PREFIX"):
        env.pop(variable, None)
    listing = subprocess.run(
        ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
        cwd=root,
        env=env,
        stdout=subprocess.PIPE,
        check=True,
    ).stdout
    staged = subprocess.run(
        ["git", "ls-files", "--stage", "-z"],
        cwd=root,
        env=env,
        stdout=subprocess.PIPE,
        check=True,
    ).stdout
    modes = {}
    for record in staged.split(b"\0"):
        if not record:
            continue
        metadata, path = record.split(b"\t", 1)
        mode, _object_id, stage = metadata.split(b" ")
        # Stage 0 is normal; in a conflict use the first available mode.
        name = os.fsdecode(path)
        if name not in modes or stage == b"0":
            modes[name] = int(mode, 8)
    return list(dict.fromkeys(os.fsdecode(path) for path in listing.split(b"\0") if path)), modes


def path_parts(name):
    parts = name.split("/")
    if any(part in ("", ".", "..") for part in parts) or private_path(parts):
        return None
    if os.name == "nt":
        for part in parts:
            # Git paths which cannot be represented safely by Win32 must not be
            # interpreted as drive names, streams, devices, or different paths.
            if (
                any(char in '<>:"\\|?*' or ord(char) < 32 for char in part)
                or part.endswith((" ", "."))
                or part.split(".", 1)[0].upper()
                in {
                    "CON",
                    "PRN",
                    "AUX",
                    "NUL",
                    *(f"COM{i}" for i in range(1, 10)),
                    *(f"LPT{i}" for i in range(1, 10)),
                }
            ):
                return None
    return parts


def missing_or_link(error):
    return error.errno in (errno.ENOENT, errno.ENOTDIR, errno.ELOOP)


def windows_open_nofollow(path):
    """Open a file itself, not a final symlink or other reparse point."""
    import ctypes
    import msvcrt
    from ctypes import wintypes

    kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
    create = kernel32.CreateFileW
    create.argtypes = [
        wintypes.LPCWSTR,
        wintypes.DWORD,
        wintypes.DWORD,
        wintypes.LPVOID,
        wintypes.DWORD,
        wintypes.DWORD,
        wintypes.HANDLE,
    ]
    create.restype = wintypes.HANDLE
    # GENERIC_READ, share read/write/delete, OPEN_EXISTING, OPEN_REPARSE_POINT.
    handle = create(str(path), 0x80000000, 7, None, 3, 0x00200000, None)
    if handle == ctypes.c_void_p(-1).value:
        raise ctypes.WinError(ctypes.get_last_error())
    try:
        return msvcrt.open_osfhandle(handle, os.O_RDONLY | os.O_BINARY)
    except BaseException:
        kernel32.CloseHandle.argtypes = [wintypes.HANDLE]
        kernel32.CloseHandle(handle)
        raise


def windows_handle_is_inside(fd, root):
    """Check the opened handle, not just a path that could traverse a junction."""
    import ctypes
    import msvcrt
    from ctypes import wintypes

    get_path = ctypes.WinDLL("kernel32", use_last_error=True).GetFinalPathNameByHandleW
    get_path.argtypes = [wintypes.HANDLE, wintypes.LPWSTR, wintypes.DWORD, wintypes.DWORD]
    get_path.restype = wintypes.DWORD
    handle = msvcrt.get_osfhandle(fd)
    size = get_path(handle, None, 0, 0)
    if not size:
        raise ctypes.WinError(ctypes.get_last_error())
    buffer = ctypes.create_unicode_buffer(size + 1)
    if not get_path(handle, buffer, len(buffer), 0):
        raise ctypes.WinError(ctypes.get_last_error())
    final = buffer.value
    if final.startswith("\\\\?\\UNC\\"):
        final = "\\\\" + final[8:]
    elif final.startswith("\\\\?\\"):
        final = final[4:]
    final = os.path.normcase(os.path.normpath(final))
    base = os.path.normcase(os.path.realpath(root))
    try:
        return os.path.commonpath((base, final)) == base
    except ValueError:
        return False


def add_entry(archive, root, name, parts, indexed_mode):
    """Add one entry without following its symlink or any parent symlink."""
    parent_fd = None
    file_fd = None
    try:
        if os.name == "nt":
            parent = root
            for part in parts[:-1]:
                parent /= part
                info = parent.lstat()
                if not stat.S_ISDIR(info.st_mode) or info.st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT:
                    return
            source = parent / parts[-1]
            info = source.lstat()
        else:
            # Holding directory descriptors and refusing symlinks closes the
            # race between checking a parent and opening its child.
            directory_flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
            parent_fd = os.open(root, directory_flags)
            for part in parts[:-1]:
                next_fd = os.open(part, directory_flags, dir_fd=parent_fd)
                os.close(parent_fd)
                parent_fd = next_fd
            info = os.stat(parts[-1], dir_fd=parent_fd, follow_symlinks=False)

        member = tarfile.TarInfo(name)
        member.mtime = info.st_mtime
        member.mode = stat.S_IMODE(info.st_mode)
        if stat.S_ISLNK(info.st_mode):
            member.type = tarfile.SYMTYPE
            member.linkname = os.readlink(source) if os.name == "nt" else os.readlink(parts[-1], dir_fd=parent_fd)
            if os.name == "nt":
                member.linkname = member.linkname.replace("\\", "/")
            archive.addfile(member)
            return
        if not stat.S_ISREG(info.st_mode):
            return
        if os.name == "nt" and info.st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT:
            return

        flags = os.O_RDONLY | getattr(os, "O_BINARY", 0) | getattr(os, "O_NOFOLLOW", 0)
        file_fd = windows_open_nofollow(source) if os.name == "nt" else os.open(parts[-1], flags, dir_fd=parent_fd)
        opened = os.fstat(file_fd)
        if not stat.S_ISREG(opened.st_mode) or not os.path.samestat(info, opened):
            raise OSError(f"File changed while preparing the archive: {name!r}")
        if os.name == "nt":
            if opened.st_file_attributes & stat.FILE_ATTRIBUTE_REPARSE_POINT:
                raise OSError(f"File changed while preparing the archive: {name!r}")
            if not windows_handle_is_inside(file_fd, root):
                raise OSError(f"File resolves outside the checkout: {name!r}")
        with os.fdopen(file_fd, "rb") as stream:
            file_fd = None
            # With core.symlinks=false Git checks symlinks out as small files
            # containing their target. Preserve the indexed link on Windows.
            if os.name == "nt" and indexed_mode == 0o120000:
                member.type = tarfile.SYMTYPE
                member.linkname = os.fsdecode(stream.read())
                archive.addfile(member)
            else:
                member.size = opened.st_size
                if os.name == "nt" and indexed_mode in (0o100644, 0o100755):
                    member.mode = indexed_mode & 0o777
                archive.addfile(member, stream)
    except OSError as error:
        if not missing_or_link(error):
            raise
    finally:
        if file_fd is not None:
            os.close(file_fd)
        if parent_fd is not None:
            os.close(parent_fd)


def create_checkout_archive(root, destination):
    """Archive nonignored working-tree files, excluding common private paths."""
    root = Path(root).resolve()
    paths, modes = git_files(root)
    flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_BINARY", 0)
    with (
        os.fdopen(os.open(destination, flags, 0o600), "wb") as output,
        tarfile.open(fileobj=output, mode="w", format=tarfile.PAX_FORMAT) as archive,
    ):
        for name in paths:
            parts = path_parts(name)
            if parts is not None:
                add_entry(archive, root, name, parts, modes.get(name))


def main():
    if not shutil.which("multipass"):
        print(
            "Multipass was not found on PATH. Install Multipass and ensure its CLI is on PATH: https://multipass.run/install",
            file=sys.stderr,
        )
        return 1
    if not shutil.which("git"):
        print("Git was not found on PATH. Install Git and ensure its CLI is on PATH.", file=sys.stderr)
        return 1

    name = f"dotfiles-test-{uuid4().hex}"
    launch_started = False
    try:
        with tempfile.TemporaryDirectory(prefix="dotfiles-vm-test-") as temporary:
            archive = Path(temporary) / "checkout.tar"
            create_checkout_archive(ROOT, archive)
            launch_started = True
            subprocess.run(
                [
                    "multipass",
                    "launch",
                    "--name",
                    name,
                    "--cpus",
                    "4",
                    "--memory",
                    "8G",
                    "--disk",
                    "60G",
                    "--cloud-init",
                    str(CLOUD_INIT),
                    "--timeout",
                    "1800",
                ],
                check=True,
            )
            subprocess.run(["multipass", "exec", name, "--", "cloud-init", "status", "--wait"], check=True)
            subprocess.run(["multipass", "exec", name, "--", "mkdir", "-m", "700", GUEST_WORKDIR], check=True)
            # Stdin avoids ambiguity between Windows drive letters and the
            # instance:path syntax used by Multipass.
            with archive.open("rb") as source:
                subprocess.run(["multipass", "transfer", "-", f"{name}:{GUEST_ARCHIVE}"], stdin=source, check=True)
            subprocess.run(["multipass", "exec", name, "--", "mkdir", "-p", GUEST_CHECKOUT], check=True)
            subprocess.run(
                ["multipass", "exec", name, "--", "tar", "-xf", GUEST_ARCHIVE, "-C", GUEST_CHECKOUT], check=True
            )
            subprocess.run(["multipass", "exec", name, "--", "rm", GUEST_ARCHIVE], check=True)
            subprocess.run(["multipass", "exec", name, "--", "rmdir", GUEST_WORKDIR], check=True)
            subprocess.run(["multipass", "exec", name, "--", "/bin/bash", "-l", GUEST_TEST], check=True)
        print("VM installer test passed.")
        return 0
    except subprocess.CalledProcessError as error:
        print(
            f"Command failed with exit status {error.returncode}: {subprocess.list2cmdline(error.cmd)}", file=sys.stderr
        )
        return 1
    except (OSError, tarfile.TarError) as error:
        print(f"VM installer test failed: {error}", file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        print("VM installer test interrupted.", file=sys.stderr)
        return 130
    finally:
        if launch_started:
            print(f"VM name: {name}\nShell: multipass shell {name}\nDelete: multipass delete {name}", flush=True)


if __name__ == "__main__":
    sys.exit(main())
