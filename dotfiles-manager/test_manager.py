from __future__ import annotations

import errno
import os
import pty
import select
import signal
import subprocess
import sys
import tempfile
import termios
import time
import traceback
import unittest
from pathlib import Path
from unittest.mock import patch

from manager import (
    LogGuard,
    Module,
    SessionLog,
    command_for,
    discover_modules,
    plan_batch,
    run_interactive,
    run_planned_batch,
)


def make_module(root: Path, name: str, *files: str) -> Path:
    directory = root / name
    directory.mkdir()
    (directory / "install.sh").write_text("# installer\n")
    for filename in files:
        (directory / filename).write_text("# module file\n")
    return directory


class DiscoveryTests(unittest.TestCase):
    def test_discovers_only_top_level_modules_and_reads_shell_marker(self) -> None:
        with tempfile.TemporaryDirectory(prefix="module tests ") as tmp:
            root = Path(tmp).resolve() / "dotfiles with spaces"
            root.mkdir()
            alpha = make_module(root, "alpha", "path.zsh")
            optional = make_module(root, "work area.optional")
            (optional / "nested").mkdir()
            (optional / "nested" / "nested.zsh").touch()
            (root / "not-module" / "nested").mkdir(parents=True)
            (root / "not-module" / "nested" / "install.sh").touch()
            (root / "module-link").symlink_to(alpha, target_is_directory=True)
            (root / "install.sh").touch()
            state = Path(tmp) / "xdg state"
            markers = state / "dotfiles" / "disabled-modules"
            markers.mkdir(parents=True)
            # A dangling symlink is still a disabling marker in zsh.
            (markers / "alpha").symlink_to("missing")

            with patch.dict(os.environ, {"XDG_STATE_HOME": str(state), "HOME": tmp}):
                modules = discover_modules(root)

            self.assertEqual(
                modules,
                [
                    Module("alpha", alpha, False, True, "disabled", False),
                    Module("work area.optional", optional, True, False, "enabled", False),
                ],
            )

            fallback = Path(tmp) / ".local" / "state" / "dotfiles" / "disabled-modules"
            fallback.mkdir(parents=True)
            (fallback / "work area.optional").touch()
            installed_fallback = Path(tmp) / ".local" / "state" / "dotfiles" / "installed-modules"
            installed_fallback.mkdir(parents=True)
            (installed_fallback / "alpha").touch()
            with patch.dict(os.environ, {"XDG_STATE_HOME": "relative", "HOME": tmp}):
                modules = discover_modules(root)
            self.assertEqual([module.integration for module in modules], ["enabled", "disabled"])
            self.assertEqual([module.recorded for module in modules], [True, False])

    def test_records_select_install_or_upgrade_and_refresh_after_changes(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve() / "modules"
            root.mkdir()
            first = make_module(root, "first", "upgrade.sh")
            second = make_module(root, "second")
            state = Path(tmp) / "state"
            records = state / "dotfiles" / "installed-modules"
            records.mkdir(parents=True)
            (records / "first").touch()

            with patch.dict(os.environ, {"XDG_STATE_HOME": str(state), "HOME": tmp}):
                first_module, second_module = discover_modules(root)
                self.assertTrue(first_module.recorded)
                self.assertEqual(first_module.install_action, "upgrade")
                self.assertEqual(
                    command_for(root, first_module, first_module.install_action), ["bash", str(first / "upgrade.sh")]
                )
                self.assertFalse(second_module.recorded)
                self.assertEqual(second_module.install_action, "install")
                self.assertEqual(
                    command_for(root, second_module, second_module.install_action), ["bash", str(second / "install.sh")]
                )

                (records / "first").unlink()
                (records / "second").touch()
                first_module, second_module = discover_modules(root)
                self.assertEqual(first_module.install_action, "install")
                self.assertEqual(
                    command_for(root, first_module, first_module.install_action), ["bash", str(first / "install.sh")]
                )
                self.assertEqual(second_module.install_action, "upgrade")
                self.assertEqual(
                    command_for(root, second_module, second_module.install_action), ["bash", str(second / "install.sh")]
                )

    def test_rejects_nonregular_and_symlink_installation_records(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "modules"
            root.mkdir()
            make_module(root, "example")
            state = Path(tmp) / "state"
            records = state / "dotfiles" / "installed-modules"
            records.mkdir(parents=True)
            marker = records / "example"
            target = Path(tmp) / "target"
            target.touch()

            with patch.dict(os.environ, {"XDG_STATE_HOME": str(state), "HOME": tmp}):
                for kind in ("symlink", "dangling symlink", "directory", "fifo", "nonempty"):
                    with self.subTest(kind=kind):
                        if kind == "symlink":
                            marker.symlink_to(target)
                        elif kind == "dangling symlink":
                            marker.symlink_to("missing")
                        elif kind == "directory":
                            marker.mkdir()
                        elif kind == "fifo":
                            os.mkfifo(marker)
                        else:
                            marker.write_text("unmanaged")
                        with self.assertRaisesRegex(ValueError, "Unsafe installation record.*example"):
                            discover_modules(root)
                        if kind == "directory":
                            marker.rmdir()
                        else:
                            marker.unlink()

    def test_rejects_unsafe_installation_state_directories(self) -> None:
        for component in ("state", "dotfiles", "installed-modules"):
            for kind in ("symlink", "dangling symlink", "file"):
                with self.subTest(component=component, kind=kind), tempfile.TemporaryDirectory() as tmp:
                    root = Path(tmp) / "modules"
                    root.mkdir()
                    make_module(root, "example")
                    state_home = Path(tmp) / "state"
                    if component != "state":
                        state_home.mkdir()
                    path = state_home if component == "state" else state_home / "dotfiles"
                    if component == "installed-modules":
                        path.mkdir()
                        path /= "installed-modules"
                    target = Path(tmp) / "target"
                    target.mkdir()
                    if kind == "symlink":
                        path.symlink_to(target, target_is_directory=True)
                    elif kind == "dangling symlink":
                        path.symlink_to("missing", target_is_directory=True)
                    else:
                        path.touch()
                    with (
                        patch.dict(os.environ, {"XDG_STATE_HOME": str(state_home), "HOME": tmp}),
                        self.assertRaisesRegex(ValueError, f"Unsafe installation state directory.*{component}"),
                    ):
                        discover_modules(root)

    def test_commands_use_individual_arguments_and_choose_upgrade(self) -> None:
        with tempfile.TemporaryDirectory(prefix="module tests ") as tmp:
            root = Path(tmp).resolve() / "dotfiles with spaces"
            root.mkdir()
            name = "module with spaces;literal.optional"
            directory = make_module(root, name, "upgrade.sh", "uninstall.sh")
            module = Module(name, directory, True, False, "enabled", False)

            self.assertEqual(command_for(root, module, "install"), ["bash", str(directory / "install.sh")])
            self.assertEqual(command_for(root, module, "upgrade"), ["bash", str(directory / "upgrade.sh")])
            self.assertEqual(command_for(root, module, "uninstall"), ["bash", str(directory / "uninstall.sh")])
            self.assertEqual(
                command_for(root, module, "disable"),
                ["bash", str(root / "script" / "module-integration"), name, "disable"],
            )
            self.assertEqual(
                command_for(root, module, "enable"),
                ["bash", str(root / "script" / "module-integration"), name, "enable"],
            )
            (directory / "upgrade.sh").unlink()
            self.assertEqual(command_for(root, module, "upgrade"), ["bash", str(directory / "install.sh")])
            (directory / "upgrade.sh").symlink_to("missing")
            with self.assertRaises(FileNotFoundError):
                command_for(root, module, "upgrade")
            with self.assertRaises(ValueError):
                command_for(root, module, "unknown")
            with self.assertRaises(ValueError):
                command_for(root, Module("../escape", directory, False, False, "enabled", False), "install")
            with self.assertRaises(ValueError):
                command_for(root, Module(name, root, True, False, "enabled", False), "install")
            (directory / "uninstall.sh").unlink()
            with self.assertRaises(FileNotFoundError):
                command_for(root, module, "uninstall")


class BatchTests(unittest.TestCase):
    def test_installs_and_upgrades_in_order_with_manager_last_and_stops_on_failure(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            manager_dir = make_module(root, "manager", "upgrade.sh")
            first_dir = make_module(root, "first")
            failing_dir = make_module(root, "failing")
            later_dir = make_module(root, "later")
            manager = Module("manager", manager_dir, False, False, "enabled", True)
            first = Module("first", first_dir, False, False, "enabled", False)
            failing = Module("failing", failing_dir, False, False, "enabled", True)
            later = Module("later", later_dir, False, False, "enabled", False)
            plan = plan_batch(root, [manager, first, failing, later], "install-upgrade", manager_dir)

            self.assertTrue(plan.handoff)
            self.assertEqual(
                plan.operations, [(first, "install"), (failing, "upgrade"), (later, "install"), (manager, "upgrade")]
            )
            outcome = run_planned_batch(plan, lambda module, action: (f"{module.name}: {action}", module != failing))
            self.assertEqual(outcome.completed, ["first: install", "failing: upgrade"])
            self.assertEqual(outcome.unrun, [(later, "install"), (manager, "upgrade")])
            self.assertEqual(outcome.skipped, [])

            successful = run_planned_batch(plan, lambda module, action: (f"{module.name}: {action}", True))
            self.assertEqual(
                successful.completed, ["first: install", "failing: upgrade", "later: install", "manager: upgrade"]
            )
            self.assertEqual(successful.unrun, [])

    def test_toggle_reverses_each_shell_state_and_skips_modules_without_shell(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp).resolve()
            active_dir = make_module(root, "active", "path.zsh")
            disabled_dir = make_module(root, "disabled", "path.zsh")
            no_shell_dir = make_module(root, "no-shell")
            active = Module("active", active_dir, False, True, "enabled", False)
            disabled = Module("disabled", disabled_dir, False, True, "disabled", False)
            no_shell = Module("no-shell", no_shell_dir, False, False, "enabled", False)
            plan = plan_batch(root, [active, disabled, no_shell], "toggle-integration", root / "manager")

            self.assertFalse(plan.handoff)
            self.assertEqual(plan.operations, [(active, "disable"), (disabled, "enable")])
            self.assertEqual(plan.skipped, [(no_shell, "disable", "no shell integration files")])
            outcome = run_planned_batch(plan, lambda module, action: (module.name, True))
            self.assertEqual(outcome.completed, ["active", "disabled"])
            self.assertEqual(outcome.skipped, plan.skipped)
            self.assertEqual(outcome.unrun, [])

            none = plan_batch(root, [no_shell], "toggle-integration", root / "manager")
            self.assertEqual(none.operations, [])
            self.assertEqual(len(none.skipped), 1)


class LogCleanupTests(unittest.TestCase):
    def test_clears_saved_logs_and_keeps_session_writable(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            path = directory / "session-current.log"
            path.touch()
            session = SessionLog(path, directory)
            session.write("private previous output\n")
            old_session = directory / "session-old.log"
            operation = directory / "operation-old.log"
            unrelated = directory / "notes.log"
            for file in (old_session, operation, unrelated):
                file.write_text("keep or delete")
            guard = LogGuard(directory)
            self.addCleanup(guard.close)

            guard.clear(session)

            self.assertFalse(old_session.exists())
            self.assertFalse(operation.exists())
            self.assertEqual(unrelated.read_text(), "keep or delete")
            self.assertNotIn("private previous output", path.read_text())
            session.write("new output\n")
            self.assertIn("new output", path.read_text())

    def test_refuses_active_sessions_and_unsafe_log_files_without_deleting(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            path = directory / "session-current.log"
            path.touch()
            session = SessionLog(path, directory)
            operation = directory / "operation-old.log"
            operation.write_text("private output")
            guard = LogGuard(directory)
            self.addCleanup(guard.close)
            other = LogGuard(directory)
            try:
                with self.assertRaisesRegex(OSError, "other running manager"):
                    guard.clear(session)
                self.assertEqual(operation.read_text(), "private output")
            finally:
                other.close()
            target = directory / "unrelated"
            target.write_text("preserve")
            unsafe = directory / "session-unsafe.log"
            unsafe.symlink_to(target)
            with self.assertRaisesRegex(OSError, "unsafe log file"):
                guard.clear(session)
            self.assertEqual(target.read_text(), "preserve")
            self.assertEqual(operation.read_text(), "private output")


class InteractiveTests(unittest.TestCase):
    def test_terminal_echo_is_not_captured_and_terminal_is_restored(self) -> None:
        with tempfile.TemporaryDirectory(prefix="module terminal ") as tmp:
            root = Path(tmp)
            log = root / "operation output.log"
            log.write_text("old output")
            log.chmod(0o666)
            signal_log = root / "signal.log"
            session_path = root / "session.log"
            session_path.touch(mode=0o600)
            session = SessionLog(session_path, root)
            session.write("Starting install: example\n")
            pid, master = pty.fork()
            if pid == 0:
                try:
                    before = termios.tcgetattr(0)
                    child = (
                        "import sys, termios\n"
                        "with open('/dev/tty', 'w') as tty:\n"
                        "    tty.write('TTY-ONLY\\n')\n"
                        "    tty.flush()\n"
                        "sys.stdout.write('PROMPT> '); sys.stdout.flush()\n"
                        "sys.stdin.readline()\n"
                        "settings = termios.tcgetattr(0)\n"
                        "settings[3] &= ~termios.ECHO\n"
                        "termios.tcsetattr(0, termios.TCSANOW, settings)\n"
                        "print('CHILD-OUTPUT', flush=True)\n"
                        "print('CHILD-ERROR', file=sys.stderr, flush=True)\n"
                        "sys.exit(7)\n"
                    )
                    status = run_interactive([sys.executable, "-c", child], root, log, session)
                    session.write(f"Install exit: {status}\n")
                    restored = termios.tcgetattr(0) == before
                    killed = run_interactive(
                        [sys.executable, "-c", "import os, signal; os.kill(os.getpid(), signal.SIGTERM)"],
                        root,
                        signal_log,
                    )

                    def report_signal(_signum: int, _frame: object) -> None:
                        is_restored = termios.tcgetattr(0) == before
                        os.write(1, f"TERM_RESTORED={is_restored}\n".encode())

                    signal.signal(signal.SIGTERM, report_signal)
                    cancel_child = (
                        "import os, signal, termios, time\n"
                        "settings = termios.tcgetattr(0)\n"
                        "settings[3] &= ~termios.ECHO\n"
                        "termios.tcsetattr(0, termios.TCSANOW, settings)\n"
                        "os.kill(os.getppid(), signal.SIGTERM)\n"
                        "time.sleep(30)\n"
                    )
                    cancelled = False
                    try:
                        run_interactive([sys.executable, "-c", cancel_child], root, root / "cancel.log")
                    except InterruptedError:
                        cancelled = True
                    os.write(1, f"CANCELLED={cancelled}\n".encode())
                    os.write(1, f"\nRESULT={status} RESTORED={restored} SIGNAL={killed}\n".encode())
                    os._exit(0)
                except BaseException:  # noqa: BLE001 — The forked child must never continue the parent test.
                    traceback.print_exc()
                    os._exit(1)

            output = bytearray()
            sent = False
            reaped = False
            deadline = time.monotonic() + 10
            try:
                while time.monotonic() < deadline:
                    readable, _, _ = select.select([master], [], [], 0.1)
                    if readable:
                        try:
                            chunk = os.read(master, 65536)
                        except OSError as error:
                            if error.errno == errno.EIO:
                                break
                            raise
                        if not chunk:
                            break
                        output.extend(chunk)
                        if not sent and b"PROMPT> " in output:
                            os.write(master, b"typed-secret\n")
                            sent = True
                else:
                    self.fail(f"Interactive operation timed out: {bytes(output)!r}")
                _, status = os.waitpid(pid, 0)
                reaped = True
                self.assertEqual(os.waitstatus_to_exitcode(status), 0, bytes(output))
            finally:
                os.close(master)
                if not reaped:
                    try:
                        os.kill(pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                    os.waitpid(pid, 0)

            self.assertIn(b"typed-secret", output)  # terminal driver echoed input to the user
            self.assertIn(b"TTY-ONLY", output)
            self.assertIn(b"RESULT=7 RESTORED=True SIGNAL=-15", output)
            self.assertIn(b"TERM_RESTORED=True", output)
            self.assertIn(b"CANCELLED=True", output)
            captured = log.read_bytes()
            self.assertIn(b"PROMPT> ", captured)
            self.assertIn(b"CHILD-OUTPUT", captured)
            self.assertIn(b"CHILD-ERROR", captured)
            self.assertNotIn(b"typed-secret", captured)
            self.assertNotIn(b"TTY-ONLY", captured)
            self.assertNotIn(b"old output", captured)
            self.assertEqual(log.stat().st_mode & 0o777, 0o600)
            complete = session_path.read_bytes()
            self.assertIn(b"Starting install: example", complete)
            self.assertIn(b"PROMPT> ", complete)
            self.assertIn(b"CHILD-OUTPUT", complete)
            self.assertIn(b"CHILD-ERROR", complete)
            self.assertIn(b"Install exit: 7", complete)
            self.assertNotIn(b"typed-secret", complete)
            self.assertNotIn(b"TTY-ONLY", complete)
            self.assertEqual(session_path.stat().st_mode & 0o777, 0o600)

    def test_session_log_rejects_replaced_file(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            path = root / "session.log"
            path.touch()
            session = SessionLog(path, root)
            target = root / "unmanaged"
            target.write_text("preserve")
            path.unlink()
            path.symlink_to(target)
            with self.assertRaises(OSError):
                session.write("unexpected")
            self.assertEqual(target.read_text(), "preserve")

    def test_missing_controlling_terminal_is_reported(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            log = Path(tmp) / "log"
            code = (
                "from manager import run_interactive\n"
                "from pathlib import Path\n"
                "try:\n"
                f"    run_interactive(['true'], Path({tmp!r}), Path({str(log)!r}))\n"
                "except RuntimeError as error:\n"
                "    print(error)\n"
                "else:\n"
                "    raise SystemExit('unexpectedly found a terminal')\n"
            )
            result = subprocess.run(
                [sys.executable, "-c", code],
                cwd=Path(__file__).parent,
                capture_output=True,
                text=True,
                start_new_session=True,
                timeout=5,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("interactive controlling terminal", result.stdout)
            self.assertFalse(log.exists())


if __name__ == "__main__":
    unittest.main()
