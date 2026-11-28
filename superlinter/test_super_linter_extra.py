from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HELPER = Path(__file__).with_name("super-linter-extra.py").resolve()


class ExtraLintTests(unittest.TestCase):
    def test_rejects_invalid_toml_and_configured_zsh_file(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "broken.toml").write_text("[broken\n")
            (root / "shell").mkdir()
            (root / "shell" / "startup").write_text("if then\n")
            (root / "shell" / "auto.zsh").write_text("if then\n")
            config = root / "policy.toml"
            config.write_text(
                '[lint]\nadditional_zsh_files = ["shell/startup"]\n[test.environment]\n'
            )

            result = subprocess.run(
                [sys.executable, str(HELPER), "lint", str(config)],
                cwd=root,
                capture_output=True,
                text=True,
                check=False,
            )

            self.assertNotEqual(result.returncode, 0)
            self.assertIn("broken.toml", result.stderr)
            self.assertIn("shell/startup", result.stderr)
            self.assertIn("shell/auto.zsh", result.stderr)

            (root / "broken.toml").write_text('[tools]\nnode = "lts"\n')
            (root / "shell" / "startup").write_text('export PATH="$PATH"\n')
            (root / "shell" / "auto.zsh").write_text('export PATH="$PATH"\n')
            result = subprocess.run(
                [sys.executable, str(HELPER), "lint", str(config)],
                cwd=root,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stderr)

            (root / "shell" / "startup").unlink()
            result = subprocess.run(
                [sys.executable, str(HELPER), "lint", str(config)],
                cwd=root,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("shell/startup", result.stderr)

    def test_discovers_nested_suites_without_running_installers(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            config = root / "policy.toml"
            config.write_text('[lint]\nadditional_zsh_files = []\n[test.environment]\n')
            (root / "new" / "nested").mkdir(parents=True)
            (root / "new" / "nested" / "test_new.py").write_text(
                'import unittest\nclass Example(unittest.TestCase):\n'
                '    def test_failure(self):\n        self.fail("discovered Python failure")\n'
            )
            (root / "new" / "nested" / "suffix_test.py").write_text(
                'import unittest\nclass Example(unittest.TestCase):\n'
                '    def test_failure(self):\n        self.fail("discovered Python suffix failure")\n'
            )
            (root / "new" / "test-shell.sh").write_text('printf "discovered shell failure\\n"\nexit 1\n')
            (root / "new" / "suffix_test.sh").write_text('printf "discovered shell suffix failure\\n"\nexit 1\n')
            (root / "new" / "install.sh").write_text('touch installer-ran\n')

            result = subprocess.run(
                [sys.executable, str(HELPER), "test", str(config)],
                cwd=root,
                capture_output=True,
                text=True,
                check=False,
            )

            self.assertNotEqual(result.returncode, 0)
            self.assertIn("discovered Python failure", result.stderr)
            self.assertIn("discovered Python suffix failure", result.stderr)
            self.assertIn("discovered shell failure", result.stdout)
            self.assertIn("discovered shell suffix failure", result.stdout)
            self.assertFalse((root / "installer-ran").exists())


if __name__ == "__main__":
    unittest.main()
