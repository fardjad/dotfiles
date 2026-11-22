from __future__ import annotations

import importlib.util
import subprocess
import tempfile
import unittest
from pathlib import Path

import tomllib

spec = importlib.util.spec_from_file_location("super_linter", Path(__file__).with_name("super-linter.py"))
assert spec and spec.loader
super_linter = importlib.util.module_from_spec(spec)
spec.loader.exec_module(super_linter)


class SnapshotTests(unittest.TestCase):
    def test_snapshot_excludes_dotenv_ignored_files_and_symlinks(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            subprocess.run(["git", "init", "-q"], cwd=root, check=True)
            (root / ".gitignore").write_text("ignored.txt\n")
            (root / "ignored.txt").write_text("ignored\n")
            (root / "source.py").write_text("print('hello')\n")
            (root / "nested").mkdir()
            (root / "nested" / ".env.local").write_text("FIXTURE=not-a-real-secret\n")
            (root / "excluded").mkdir()
            (root / "excluded" / "source.py").write_text("print('excluded')\n")
            (root / "excluded-more").mkdir()
            (root / "excluded-more" / "source.py").write_text("print('included')\n")
            (root / "linked.py").symlink_to("source.py")

            paths = super_linter.eligible_files(root, exclude=("excluded",))
            base, workspace = root / "base", root / "workspace"
            super_linter.snapshot(root, base, workspace, paths)

            self.assertTrue((workspace / "source.py").is_file())
            self.assertFalse((workspace / "nested" / ".env.local").exists())
            self.assertFalse((workspace / "ignored.txt").exists())
            self.assertFalse((workspace / "linked.py").exists())
            self.assertFalse((workspace / "excluded" / "source.py").exists())
            self.assertTrue((workspace / "excluded-more" / "source.py").is_file())
            self.assertIn(Path("excluded/source.py"), super_linter.eligible_files(root))

    def test_lazyvim_source_is_included_but_generated_metadata_is_excluded(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            subprocess.run(["git", "init", "-q"], cwd=root, check=True)
            config_dir = root / "lazyvim" / "config.symlink"
            config_dir.mkdir(parents=True)
            for name in ("init.lua", "lazy-lock.json", "lazyvim.json"):
                (config_dir / name).write_text("fixture\n")
            with Path(__file__).with_name("config.toml").open("rb") as source:
                config = tomllib.load(source)

            paths = super_linter.eligible_files(root, exclude=tuple(config["lint"]["exclude"]))

            self.assertIn(Path("lazyvim/config.symlink/init.lua"), paths)
            self.assertNotIn(Path("lazyvim/config.symlink/lazy-lock.json"), paths)
            self.assertNotIn(Path("lazyvim/config.symlink/lazyvim.json"), paths)

    def test_fix_rejects_concurrent_change_before_writing_any_file(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "repo"
            base = Path(directory) / "base"
            workspace = Path(directory) / "workspace"
            for location in (root, base, workspace):
                location.mkdir()
                (location / "a.py").write_text("old a\n")
                (location / "b.py").write_text("old b\n")
            (workspace / "a.py").write_text("fixed a\n")
            (workspace / "b.py").write_text("fixed b\n")
            (root / "b.py").write_text("concurrent edit\n")

            with self.assertRaisesRegex(RuntimeError, "File changed while Super-Linter"):
                super_linter.apply_changes(root, base, workspace, [Path("a.py"), Path("b.py")])

            self.assertEqual("old a\n", (root / "a.py").read_text())
            self.assertEqual("concurrent edit\n", (root / "b.py").read_text())


if __name__ == "__main__":
    unittest.main()
