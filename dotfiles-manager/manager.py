"""Discover modules and run their scripts without logging terminal input."""

from __future__ import annotations

import fcntl
import os
import signal
import stat
import subprocess
import termios
import threading
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path
from typing import Generic, TypeVar


@dataclass(frozen=True)
class Module:
    name: str
    directory: Path
    optional: bool
    has_shell: bool
    integration: str
    recorded: bool

    @property
    def install_action(self) -> str:
        """Select the lifecycle action from the historical installer record."""
        return "upgrade" if self.recorded else "install"


def _valid_name(name: str) -> bool:
    return isinstance(name, str) and name not in ("", ".", "..") and "/" not in name and name.isprintable()


def _state_home() -> Path:
    state_home = os.environ.get("XDG_STATE_HOME", "")
    if state_home.startswith("/"):
        return Path(state_home)
    return Path(os.environ.get("HOME") or Path.home()) / ".local" / "state"


def discover_modules(root: Path) -> list[Module]:
    """Return actual top-level modules, including explicitly optional ones.

    Integration reflects the shell marker only; it is not an installation
    status. A dangling marker symlink is disabled too, as in zshrc. An
    installation record indicates a successful installer run, not the current
    state of installed packages.
    """
    root = Path(root).resolve()
    state_home = _state_home()
    state = state_home / "dotfiles"
    markers = state / "disabled-modules"
    installed_markers = state / "installed-modules"
    for state_directory in (state_home, state, installed_markers):
        try:
            directory_stat = state_directory.lstat()
        except FileNotFoundError:
            break
        if not stat.S_ISDIR(directory_stat.st_mode):
            raise ValueError(
                f"Unsafe installation state directory {state_directory}: expected a real directory, not a symlink or other file type"
            )
    modules = []
    for directory in root.iterdir():
        if (
            not _valid_name(directory.name)
            or directory.is_symlink()
            or not directory.is_dir()
            or not (directory / "install.sh").is_file()
        ):
            continue
        marker = markers / directory.name
        installed_marker = installed_markers / directory.name
        try:
            marker_stat = installed_marker.lstat()
        except FileNotFoundError:
            recorded = False
        else:
            if not stat.S_ISREG(marker_stat.st_mode) or marker_stat.st_size != 0:
                raise ValueError(
                    f"Unsafe installation record {installed_marker}: expected an empty regular file, not a symlink or unmanaged content"
                )
            recorded = True
        # zsh's *.zsh glob does not include hidden files.
        has_shell = any(
            not fragment.name.startswith(".") and fragment.is_file() for fragment in directory.glob("*.zsh")
        )
        modules.append(
            Module(
                name=directory.name,
                directory=directory,
                optional=directory.name.endswith(".optional"),
                has_shell=has_shell,
                integration="disabled" if marker.exists() or marker.is_symlink() else "enabled",
                recorded=recorded,
            )
        )
    return sorted(modules, key=lambda module: module.name)


def command_for(root: Path, module: Module, action: str) -> list[str]:
    """Build an argv without interpolating paths or names into a shell."""
    if action not in ("install", "upgrade", "uninstall", "enable", "disable"):
        raise ValueError(f"Invalid module action: {action!r}")
    if not _valid_name(module.name):
        raise ValueError(f"Invalid module name: {module.name!r}")

    root = Path(root).resolve()
    directory = root / module.name
    if (
        directory.is_symlink()
        or not directory.is_dir()
        or not (directory / "install.sh").is_file()
        or Path(module.directory).resolve() != directory
    ):
        raise ValueError(f"Not a top-level dotfiles module: {module.name!r}")

    if action in ("enable", "disable"):
        return ["bash", str(root / "script" / "module-integration"), module.name, action]

    script = directory / ("uninstall.sh" if action == "uninstall" else "install.sh")
    upgrade = directory / "upgrade.sh"
    if action == "upgrade" and (upgrade.exists() or upgrade.is_symlink()):
        script = upgrade
    if not script.is_file():
        raise FileNotFoundError(f"Module {module.name!r} has no usable {script.name}")
    return ["bash", str(script)]


@dataclass(frozen=True)
class BatchPlan:
    operations: list[tuple[Module, str]]
    skipped: list[tuple[Module, str, str]]
    handoff: bool


T = TypeVar("T")


@dataclass(frozen=True)
class BatchRun(Generic[T]):
    completed: list[T]
    skipped: list[tuple[Module, str, str]]
    unrun: list[tuple[Module, str]]


def plan_batch(root: Path, modules: list[Module], action: str, manager_directory: Path) -> BatchPlan:
    """Resolve per-module actions and report inapplicable targets before confirmation."""
    if action not in {"install-upgrade", "uninstall", "toggle-integration"}:
        raise ValueError(f"Invalid batch action: {action!r}")
    operations = []
    skipped = []
    for module in modules:
        if action == "install-upgrade":
            selected_action = module.install_action
        elif action == "toggle-integration":
            selected_action = "disable" if module.integration == "enabled" else "enable"
        else:
            selected_action = action
        reason = None
        if action == "toggle-integration" and not module.has_shell:
            reason = "no shell integration files"
        elif selected_action == "uninstall":
            try:
                command_for(root, module, selected_action)
            except (OSError, ValueError) as exc:
                reason = str(exc) or type(exc).__name__
        if reason:
            skipped.append((module, selected_action, reason))
        else:
            operations.append((module, selected_action))
    manager_directory = manager_directory.resolve()

    def is_self_operation(item: tuple[Module, str]) -> bool:
        module, selected_action = item
        return module.directory.resolve() == manager_directory and selected_action in {
            "install",
            "upgrade",
            "uninstall",
        }

    operations.sort(key=is_self_operation)
    return BatchPlan(operations, skipped, any(is_self_operation(item) for item in operations))


def run_planned_batch(plan: BatchPlan, run: Callable[[Module, str], tuple[T, bool]]) -> BatchRun[T]:
    """Keep completed and skipped outcomes, and stop on the first failed step."""
    completed = []
    for index, (module, action) in enumerate(plan.operations):
        result, succeeded = run(module, action)
        completed.append(result)
        if not succeeded:
            return BatchRun(completed, plan.skipped, plan.operations[index + 1 :])
    return BatchRun(completed, plan.skipped, [])


def _open_private_log(path: Path) -> int:
    # Do not follow a symlink or truncate a hard-linked or non-regular file.
    flags = os.O_WRONLY | os.O_CREAT | os.O_NONBLOCK | os.O_NOFOLLOW
    fd = os.open(path, flags, 0o600)
    try:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_nlink != 1:
            raise OSError(f"Not a private regular log file: {path}")
        os.fchmod(fd, 0o600)
        os.ftruncate(fd, 0)
        return fd
    except BaseException:
        os.close(fd)
        raise


def _write_all(fd: int, data: bytes) -> None:
    view = memoryview(data)
    while view:
        written = os.write(fd, view)
        if written == 0:
            raise OSError("Writing operation output made no progress")
        view = view[written:]


class LogGuard:
    """Keep log cleanup exclusive with respect to active manager sessions."""

    def __init__(self, directory: Path) -> None:
        self.directory = directory
        self.fd = os.open(directory / ".manager.lock", os.O_RDWR | os.O_CREAT | os.O_NONBLOCK | os.O_NOFOLLOW, 0o600)
        try:
            info = os.fstat(self.fd)
            if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_nlink != 1:
                raise OSError("Not a private manager log lock")
            os.fchmod(self.fd, 0o600)
            fcntl.flock(self.fd, fcntl.LOCK_SH)
        except BaseException:
            os.close(self.fd)
            raise

    def close(self) -> None:
        os.close(self.fd)

    def clear(self, session: SessionLog) -> None:
        if session.path.parent != self.directory:
            raise OSError("Session log is outside the manager log directory")
        try:
            fcntl.flock(self.fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            fcntl.flock(self.fd, fcntl.LOCK_SH)
            raise OSError("Close other running manager sessions before clearing logs") from None
        try:
            fd = session.open_append()
            os.close(fd)
            paths = []
            for path in self.directory.iterdir():
                if (
                    path == session.path
                    or not path.name.endswith(".log")
                    or not path.name.startswith(("session-", "operation-"))
                ):
                    continue
                info = path.lstat()
                if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_nlink != 1:
                    raise OSError(f"Refusing unsafe log file: {path}")
                paths.append(path)
            for path in paths:
                path.unlink()
            session.reset()
        finally:
            fcntl.flock(self.fd, fcntl.LOCK_SH)


class SessionLog:
    """Append session events and captured process output to one private file."""

    def __init__(self, path: Path, root: Path) -> None:
        self.path = path
        fd = os.open(path, os.O_WRONLY | os.O_APPEND | os.O_NONBLOCK | os.O_NOFOLLOW)
        try:
            info = os.fstat(fd)
            if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_nlink != 1:
                raise OSError(f"Not a private regular session log: {path}")
            os.fchmod(fd, 0o600)
            self._identity = (info.st_dev, info.st_ino)
            self._header = (
                f"Dotfiles manager session\nRepository: {root}\n"
                "Captured: manager events and child stdout/stderr. Terminal-only output and typed input are not captured.\n"
                "Script output can contain sensitive information; review before sharing.\n"
            ).encode("utf-8", errors="backslashreplace")
            _write_all(fd, self._header)
        finally:
            os.close(fd)

    def open_append(self) -> int:
        fd = os.open(self.path, os.O_WRONLY | os.O_APPEND | os.O_NONBLOCK | os.O_NOFOLLOW)
        try:
            info = os.fstat(fd)
            if (
                not stat.S_ISREG(info.st_mode)
                or info.st_uid != os.getuid()
                or info.st_nlink != 1
                or (info.st_dev, info.st_ino) != self._identity
            ):
                raise OSError(f"Session log was replaced or is not private: {self.path}")
            os.fchmod(fd, 0o600)
            return fd
        except BaseException:
            os.close(fd)
            raise

    def write(self, text: str) -> None:
        fd = self.open_append()
        try:
            _write_all(fd, text.encode("utf-8", errors="backslashreplace"))
        finally:
            os.close(fd)

    def reset(self) -> None:
        fd = self.open_append()
        try:
            os.ftruncate(fd, 0)
            _write_all(fd, self._header)
        finally:
            os.close(fd)


class _OperationTerminated(BaseException):
    def __init__(self, signum: int) -> None:
        self.signum = signum


def _terminate_operation(signum: int, _frame: object) -> None:
    raise _OperationTerminated(signum)


def run_interactive(command: list[str], cwd: Path, log_path: Path, session: SessionLog | None = None) -> int:
    """Run an operation with terminal input and capture its output.

    The controlling terminal supplies stdin directly, so its input and echo
    never pass through the log. Stdout and stderr are piped and copied to both
    the terminal and a private log. Output written directly to /dev/tty is
    visible but not logged; a program can still print secrets itself. Because
    stdout and stderr are pipes, they do not report themselves as terminals.
    """
    try:
        tty = os.open("/dev/tty", os.O_RDWR | os.O_NOCTTY)
    except OSError as error:
        raise RuntimeError("An interactive controlling terminal is required to run module operations") from error

    log = None
    session_fd = None
    process = None
    old_handlers = {}
    interrupted = None
    try:
        if not os.isatty(tty) or os.tcgetpgrp(tty) != os.getpgrp():
            raise RuntimeError("Module operations require a foreground interactive terminal")
        terminal_settings = termios.tcgetattr(tty)
        try:
            log = _open_private_log(Path(log_path))
            if session is not None:
                session_fd = session.open_append()
            # Terminal-generated interrupts go to both the child and the app.
            # Keep the app alive while the child handles them; caught handlers
            # reset to their default disposition when the child execs.
            if threading.current_thread() is threading.main_thread():
                for sig in (signal.SIGINT, signal.SIGQUIT):
                    old_handlers[sig] = signal.signal(sig, lambda _signum, _frame: None)
                for sig in (signal.SIGTERM, signal.SIGHUP):
                    old_handlers[sig] = signal.signal(sig, _terminate_operation)
            process = subprocess.Popen(
                command,
                cwd=cwd,
                stdin=tty,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                close_fds=True,
            )
            output_error = None
            terminal_failed = False
            log_failed = False
            session_failed = False
            assert process.stdout is not None
            while chunk := os.read(process.stdout.fileno(), 65536):
                if not terminal_failed:
                    try:
                        _write_all(tty, chunk)
                    except OSError as error:
                        terminal_failed = True
                        output_error = output_error or error
                if not log_failed:
                    try:
                        _write_all(log, chunk)
                    except OSError as error:
                        log_failed = True
                        output_error = output_error or error
                if session_fd is not None and not session_failed:
                    try:
                        _write_all(session_fd, chunk)
                    except OSError as error:
                        session_failed = True
                        output_error = output_error or error
            status = process.wait()
            if output_error is not None:
                raise OSError(f"Could not write operation output: {output_error}") from output_error
            return status
        except _OperationTerminated as error:
            interrupted = error.signum
        finally:
            # Finish cleanup even if another signal arrives during cancellation.
            for sig in old_handlers:
                signal.signal(sig, signal.SIG_IGN)
            try:
                if process is not None:
                    if process.poll() is None:
                        process.terminate()
                        try:
                            process.wait(timeout=2)
                        except subprocess.TimeoutExpired:
                            process.kill()
                            process.wait()
                    if process.stdout is not None:
                        process.stdout.close()
            finally:
                try:
                    termios.tcsetattr(tty, termios.TCSANOW, terminal_settings)
                finally:
                    for sig, handler in old_handlers.items():
                        signal.signal(sig, handler)
        if interrupted is not None:
            # Honor the app's original signal disposition after restoring tty.
            os.kill(os.getpid(), interrupted)
            raise InterruptedError(f"Module operation interrupted by signal {interrupted}")
    finally:
        if session_fd is not None:
            os.close(session_fd)
        if log is not None:
            os.close(log)
        os.close(tty)
