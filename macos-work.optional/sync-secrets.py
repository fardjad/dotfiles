#!/usr/bin/env python3
"""Import (encrypt), apply (decrypt), or diff manifest-declared work secrets using age."""

from __future__ import annotations

import argparse
import difflib
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import tomllib

SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
DEFAULT_MANIFEST = SCRIPT_DIR / "secrets" / "manifest.toml"
DEFAULT_KEY_FILE = pathlib.Path(
    os.environ.get("AGE_KEY_FILE", str(pathlib.Path.home() / ".config" / "age" / "keys.txt"))
)


def resolve_local(base_dir: pathlib.Path, raw: str) -> pathlib.Path:
    if raw.startswith("~"):
        return pathlib.Path(raw).expanduser()
    path = pathlib.Path(raw)
    return path if path.is_absolute() else (base_dir / path).resolve()


def run_age(args: list[str]) -> subprocess.CompletedProcess[bytes]:
    return subprocess.run(["age", *args], capture_output=True)


def decrypt_bytes(enc_path: pathlib.Path, key_file: pathlib.Path) -> bytes:
    proc = run_age(["-d", "-i", str(key_file), str(enc_path)])
    if proc.returncode != 0:
        raise RuntimeError(proc.stderr.decode("utf-8", errors="replace").strip() or f"age decrypt failed for {enc_path}")
    return proc.stdout


def encrypt_file(src: pathlib.Path, dst: pathlib.Path, recipient_file: pathlib.Path) -> None:
    dst.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(dir=dst.parent, prefix=f".{dst.name}.", suffix=".tmp")
    os.close(fd)
    try:
        proc = run_age(["-R", str(recipient_file), "-o", tmp_name, str(src)])
        if proc.returncode != 0:
            raise RuntimeError(proc.stderr.decode("utf-8", errors="replace").strip() or f"age encrypt failed for {src}")
        os.replace(tmp_name, dst)
    except Exception:
        if os.path.exists(tmp_name):
            os.unlink(tmp_name)
        raise


def write_secure(path: pathlib.Path, content: bytes, mode: int | None, dir_mode: int | None) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if dir_mode is not None:
        os.chmod(path.parent, dir_mode)
    fd, tmp_name = tempfile.mkstemp(dir=path.parent, prefix=f".{path.name}.", suffix=".tmp")
    try:
        with os.fdopen(fd, "wb") as fh:
            fh.write(content)
        if mode is not None:
            os.chmod(tmp_name, mode)
        os.replace(tmp_name, path)
    except Exception:
        if os.path.exists(tmp_name):
            os.unlink(tmp_name)
        raise


def parse_mode(raw: str | None) -> int | None:
    return int(raw, 8) if raw else None


def require_prereqs(need_key: bool, key_file: pathlib.Path, optional: bool) -> bool:
    if shutil.which("age") is None:
        if optional:
            print("age is not installed; skipping encrypted work secrets.")
            return False
        raise RuntimeError("age is not installed")
    if need_key and not key_file.is_file():
        if optional:
            print(f"age key not found at {key_file}; skipping encrypted work secrets.")
            return False
        raise RuntimeError(f"age private key not found at {key_file}")
    return True


def cmd_import(base_dir: pathlib.Path, recipient_file: pathlib.Path, entries: list[dict], key_file: pathlib.Path) -> int:
    if not require_prereqs(need_key=False, key_file=key_file, optional=False):
        return 0
    if not recipient_file.is_file():
        raise RuntimeError(f"missing recipient file: {recipient_file} (put your age public key there first)")

    for entry in entries:
        name = entry["name"]
        local_path = resolve_local(base_dir, entry["local"])
        enc_path = base_dir / entry["encrypted"]

        if not local_path.is_file():
            print(f"skip {name} ({local_path} not found)")
            continue

        local_bytes = local_path.read_bytes()
        if enc_path.is_file() and key_file.is_file():
            try:
                if decrypt_bytes(enc_path, key_file) == local_bytes:
                    print(f"unchanged {name}")
                    continue
            except RuntimeError:
                pass

        encrypt_file(local_path, enc_path, recipient_file)
        print(f"encrypted {name} -> {enc_path}")
    return 0


def cmd_apply(base_dir: pathlib.Path, entries: list[dict], key_file: pathlib.Path, optional: bool) -> int:
    if not require_prereqs(need_key=True, key_file=key_file, optional=optional):
        return 0

    for entry in entries:
        name = entry["name"]
        local_path = resolve_local(base_dir, entry["local"])
        enc_path = base_dir / entry["encrypted"]

        if not enc_path.is_file():
            print(f"skip {name} ({enc_path} not found)")
            continue

        plaintext = decrypt_bytes(enc_path, key_file)
        write_secure(local_path, plaintext, parse_mode(entry.get("mode")), parse_mode(entry.get("dir_mode")))
        print(f"decrypted {name} -> {local_path}")

        post = entry.get("post_decrypt")
        if post:
            cmd = [part.format(local=str(local_path)) for part in post]
            subprocess.run(cmd, cwd=base_dir, check=True)
    return 0


def cmd_diff(base_dir: pathlib.Path, entries: list[dict], key_file: pathlib.Path) -> int:
    if not require_prereqs(need_key=True, key_file=key_file, optional=False):
        return 0

    rc = 0
    for entry in entries:
        name = entry["name"]
        local_path = resolve_local(base_dir, entry["local"])
        enc_path = base_dir / entry["encrypted"]

        if not enc_path.is_file():
            print(f"=== {name}: no encrypted file in repo ({enc_path}) ===")
            continue

        repo_bytes = decrypt_bytes(enc_path, key_file)
        if not local_path.is_file():
            print(f"=== {name}: local file missing ({local_path}) ===")
            rc = 1
            continue

        local_bytes = local_path.read_bytes()
        if repo_bytes == local_bytes:
            print(f"=== {name}: in sync ===")
            continue

        print(f"=== {name}: differs (repo vs local) ===")
        diff_lines = difflib.unified_diff(
            repo_bytes.decode("utf-8", errors="replace").splitlines(keepends=True),
            local_bytes.decode("utf-8", errors="replace").splitlines(keepends=True),
            fromfile=f"repo:{enc_path.name}",
            tofile=f"local:{local_path}",
        )
        sys.stdout.writelines(diff_lines)
        rc = 1
    return rc


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["import", "apply", "diff"])
    parser.add_argument("--manifest", type=pathlib.Path, default=DEFAULT_MANIFEST)
    parser.add_argument("--key", type=pathlib.Path, default=DEFAULT_KEY_FILE)
    parser.add_argument("--optional", action="store_true", help="Exit 0 when age or key is absent (for install.sh)")
    args = parser.parse_args()

    manifest_path = args.manifest.resolve()
    base_dir = manifest_path.parent
    manifest = tomllib.loads(manifest_path.read_text(encoding="utf-8"))
    recipient_file = base_dir / manifest.get("recipient", "recipient.txt")
    entries = manifest.get("files", [])

    if args.action == "import":
        return cmd_import(base_dir, recipient_file, entries, args.key)
    if args.action == "apply":
        return cmd_apply(base_dir, entries, args.key, args.optional)
    return cmd_diff(base_dir, entries, args.key)


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"error: {exc}", file=sys.stderr)
        raise SystemExit(1)
