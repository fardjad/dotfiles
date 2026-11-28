import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class ZshUninstallTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name).resolve()
        self.repo = self.root / "dotfiles"
        self.module = self.repo / "zsh"
        self.module.mkdir(parents=True)
        (self.repo / "script").mkdir()
        shutil.copy(ROOT / "script/bootstrap.bash", self.repo / "script")
        for name in ("uninstall.sh", "Brewfile"):
            shutil.copy(ROOT / "zsh" / name, self.module)
        self.home = self.root / "home"
        self.home.mkdir()
        for name in ("zshrc", "zsh_plugins.txt", "fsh"):
            source = self.module / f"{name}.symlink"
            source.write_text("config\n")
            (self.home / f".{name}").symlink_to(source)
        self.prefix = self.root / "brew"
        self.cellar = self.prefix / "Cellar/zsh/1/bin"
        self.cellar.mkdir(parents=True)
        self.binary = self.cellar / "zsh"
        self.binary.write_text("binary\n")
        (self.prefix / "bin").mkdir()
        self.brew_zsh = self.prefix / "bin/zsh"
        self.brew_zsh.symlink_to(self.binary)
        self.shell = self.root / "login-shell"
        self.shell.write_text(f"{self.brew_zsh}\n")
        self.packages = self.root / "packages"
        self.packages.mkdir()
        for name in ("zsh", "antidote"):
            (self.packages / name).touch()
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.script("id", 'test "$*" = "-un" || exit 1\nprintf "tester\\n"\n')
        self.script(
            "getent",
            """
[ "${LOOKUP_FAIL:-}" != 1 ] || exit 1
[ "$*" = "passwd tester" ] || exit 1
printf 'tester:x:1000:1000::/home/tester:%s\\n' "$(cat "$LOGIN_SHELL_FILE")"
""",
        )
        self.script(
            "dscl",
            """
[ "${LOOKUP_FAIL:-}" != 1 ] || exit 1
[ "$*" = ". -read /Users/tester UserShell" ] || exit 1
printf 'UserShell: %s\\n' "$(cat "$LOGIN_SHELL_FILE")"
""",
        )
        self.script(
            "grep",
            """
case "$*" in
  *" /etc/shells") [ "${NO_SYSTEM_SHELLS:-}" != 1 ] ;;
  *) exec /usr/bin/grep "$@" ;;
esac
""",
        )
        self.script(
            "chsh",
            """
[ "${CHSH_FAIL:-}" != 1 ] || exit 1
case "$*" in
  "-u tester -s /bin/zsh"|"tester -s /bin/zsh") shell=/bin/zsh ;;
  "-u tester -s /bin/bash"|"tester -s /bin/bash") shell=/bin/bash ;;
  *) exit 1 ;;
esac
printf '%s\\n' "$shell" >> "$CHSH_LOG"
[ "${CHSH_NO_CHANGE:-}" = 1 ] || printf '%s\\n' "$shell" > "$LOGIN_SHELL_FILE"
""",
        )
        self.script(
            "sudo",
            """
[ "$1" = chsh ] || exit 1
exec "$@"
""",
        )
        self.script(
            "brew",
            """
case "$*" in
  --prefix) printf '%s\\n' "$BREW_PREFIX" ;;
  --cellar) printf '%s/Cellar\\n' "$BREW_PREFIX" ;;
  'list --formula --full-name')
    for name in zsh antidote; do [ ! -f "$PACKAGES/$name" ] || printf '%s\\n' "$name"; done ;;
  'uninstall --formula zsh'|'uninstall --formula antidote')
    name="$3"
    if [ "$name" = zsh ] && [ "$(cat "$LOGIN_SHELL_FILE")" = "$BREW_PREFIX/bin/zsh" ]; then
      printf 'refusing to remove current login shell\\n' >&2
      exit 1
    fi
    rm -f "$PACKAGES/$name" ;;
  *) printf 'unexpected brew command: %s\\n' "$*" >&2; exit 1 ;;
esac
""",
        )
        self.chsh_log = self.root / "chsh-log"
        self.bash_env = self.root / "bash-env"
        self.bash_env.write_text("OSTYPE=linux-gnu\n")
        self.env = {
            **os.environ,
            "HOME": str(self.home),
            "PATH": f"{self.bin}:/usr/bin:/bin",
            "XDG_STATE_HOME": str(self.root / "state"),
            "BREW_PREFIX": str(self.prefix),
            "PACKAGES": str(self.packages),
            "LOGIN_SHELL_FILE": str(self.shell),
            "CHSH_LOG": str(self.chsh_log),
            "BASH_ENV": str(self.bash_env),
        }

    def script(self, name, content):
        path = self.bin / name
        path.write_text("#!/bin/sh\nset -eu\n" + content)
        path.chmod(0o755)

    def uninstall(self, **env):
        return subprocess.run(
            ["/bin/bash", str(self.module / "uninstall.sh")],
            env={**self.env, **env},
            text=True,
            capture_output=True,
            check=False,
        )

    def test_managed_shell_is_changed_before_removal_on_linux_and_macos(self):
        system_shell = next(
            path
            for path in ("/bin/zsh", "/bin/bash")
            if os.access(path, os.X_OK) and os.path.realpath(path).startswith(("/bin/", "/usr/bin/"))
        )
        for platform in ("linux-gnu", "darwin23"):
            with self.subTest(platform=platform):
                shutil.rmtree(self.root / "state", ignore_errors=True)
                self.bash_env.write_text(f"OSTYPE={platform}\n")
                self.shell.write_text(f"{self.brew_zsh}\n")
                for name in ("zsh", "antidote"):
                    (self.packages / name).touch()
                result = self.uninstall()
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertEqual(self.shell.read_text().strip(), system_shell)
                self.assertFalse((self.packages / "zsh").exists())

    def test_unrelated_login_shell_is_preserved(self):
        self.shell.write_text("/bin/bash\n")
        result = self.uninstall()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(self.shell.read_text(), "/bin/bash\n")
        self.assertFalse(self.chsh_log.exists())
        self.assertFalse((self.packages / "zsh").exists())

    def test_symlinked_homebrew_shell_is_changed(self):
        alias = self.root / "shell-alias"
        alias.symlink_to(self.binary)
        self.shell.write_text(f"{alias}\n")
        result = self.uninstall()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn(self.shell.read_text().strip(), ("/bin/zsh", "/bin/bash"))
        self.assertFalse((self.packages / "zsh").exists())

    def test_failures_preserve_packages_and_configuration(self):
        for failure in ("CHSH_FAIL", "CHSH_NO_CHANGE", "LOOKUP_FAIL", "NO_SYSTEM_SHELLS"):
            with self.subTest(failure=failure):
                result = self.uninstall(**{failure: "1"})
                self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertEqual(self.shell.read_text().strip(), str(self.brew_zsh))
                self.assertTrue((self.packages / "zsh").exists())
                self.assertTrue((self.packages / "antidote").exists())
                self.assertTrue((self.home / ".zshrc").is_symlink())

    def test_missing_managed_shell_is_restored(self):
        self.binary.unlink()
        result = self.uninstall()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn(self.shell.read_text().strip(), ("/bin/zsh", "/bin/bash"))
        self.assertFalse((self.packages / "zsh").exists())


if __name__ == "__main__":
    unittest.main()
