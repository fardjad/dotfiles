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
            config = root / "policy.toml"
            config.write_text(
                '[lint]\nzsh_files = ["shell/startup"]\n[test]\npython_dirs = []\nshell_suites = []\n[test.environment]\n'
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

            (root / "broken.toml").write_text('[tools]\nnode = "lts"\n')
            (root / "shell" / "startup").write_text('export PATH="$PATH"\n')
            result = subprocess.run(
                [sys.executable, str(HELPER), "lint", str(config)],
                cwd=root,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main()
