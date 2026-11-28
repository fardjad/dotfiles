import contextlib
import io
import os
import re
import shutil
import subprocess
import tarfile
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import run as runner


class CheckoutArchiveTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.root = self.base / "checkout with spaces"
        self.root.mkdir()
        environment = patch.dict(os.environ, {"GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": os.devnull})
        environment.start()
        self.addCleanup(environment.stop)
        self.git("init", "--quiet")

    def git(self, *args):
        subprocess.run(["git", *args], cwd=self.root, check=True, capture_output=True)

    def put(self, relative, content):
        path = self.root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content)
        return path

    def archive(self):
        path = self.base / "checkout.tar"
        runner.create_checkout_archive(self.root, path)
        return tarfile.open(path, "r")

    def test_archive_includes_current_checkout_but_excludes_private_and_ignored_files(self):
        self.put(".gitignore", b"ignored.txt\n")
        program = self.put("program.sh", b"old version\n")
        program.chmod(0o755)
        self.put("deleted.txt", b"deleted\n")
        for path in (
            ".env.staging",
            ".envrc",
            "service.env.local",
            "keys/private.key",
            ".ssh/config",
            "app/credentials.json",
            ".config/gcloud/config",
        ):
            self.put(path, b"private fixture\n")
        self.git("add", "-f", "--", ".")
        self.git("update-index", "--chmod=+x", "--", "program.sh")
        program.write_bytes(b"modified version\n")
        (self.root / "deleted.txt").unlink()
        self.put("ignored.txt", b"ignored\n")
        self.put(".venv/user-state", b"state\n")
        self.put("new file.txt", b"untracked\n")
        self.put("script/vm-test/guest-test.sh", b"guest test\n")

        with self.archive() as archive:
            self.assertEqual(
                set(archive.getnames()),
                {
                    ".gitignore",
                    "program.sh",
                    "new file.txt",
                    "script/vm-test/guest-test.sh",
                },
            )
            self.assertEqual(archive.extractfile("program.sh").read(), b"modified version\n")
            self.assertEqual(archive.getmember("program.sh").mode & 0o777, 0o755)
            self.assertEqual(archive.extractfile("new file.txt").read(), b"untracked\n")
            self.assertEqual(archive.extractfile("script/vm-test/guest-test.sh").read(), b"guest test\n")

    def test_symlinks_are_preserved_without_following_a_replaced_parent(self):
        self.put("managed/tracked.txt", b"tracked\n")
        self.git("add", "--", "managed/tracked.txt")
        outside = self.base / "outside"
        outside.mkdir()
        (outside / "tracked.txt").write_bytes(b"outside private content\n")
        shutil.rmtree(self.root / "managed")
        try:
            (self.root / "managed").symlink_to(outside, target_is_directory=True)
            (self.root / "file-link").symlink_to(outside / "tracked.txt")
        except (OSError, NotImplementedError) as error:
            self.skipTest(f"Host cannot create symlinks: {error}")

        with self.archive() as archive:
            self.assertTrue(archive.getmember("file-link").issym())
            self.assertNotIn("managed/tracked.txt", archive.getnames())
            if "managed" in archive.getnames():
                self.assertTrue(archive.getmember("managed").issym())
        self.assertNotIn(b"outside private content", (self.base / "checkout.tar").read_bytes())

    @unittest.skipUnless(os.name == "nt", "Git symlink placeholders are specific to Windows")
    def test_windows_git_symlink_placeholder_is_archived_as_a_symlink(self):
        target = b"relative/target"
        object_id = (
            subprocess.run(
                ["git", "hash-object", "-w", "--stdin"], cwd=self.root, input=target, stdout=subprocess.PIPE, check=True
            )
            .stdout.decode()
            .strip()
        )
        self.git("update-index", "--add", "--cacheinfo", f"120000,{object_id},link")
        self.put("link", target)
        with self.archive() as archive:
            member = archive.getmember("link")
            self.assertTrue(member.issym())
            self.assertEqual(member.linkname, "relative/target")

    def test_failed_launch_reports_retained_vm_and_recovery_commands(self):
        real_run = subprocess.run

        def run_or_fail_launch(args, **kwargs):
            if args[0] == "multipass":
                raise subprocess.CalledProcessError(1, args)
            return real_run(args, **kwargs)

        stdout, stderr = io.StringIO(), io.StringIO()
        with (
            patch.object(runner, "ROOT", self.root),
            patch.object(runner.shutil, "which", return_value="available"),
            patch.object(runner.subprocess, "run", side_effect=run_or_fail_launch),
            contextlib.redirect_stdout(stdout),
            contextlib.redirect_stderr(stderr),
        ):
            result = runner.main()
        self.assertEqual(result, 1)
        self.assertIn("Command failed", stderr.getvalue())
        name = re.search(r"VM name: (dotfiles-test-[0-9a-f]{32})", stdout.getvalue()).group(1)
        self.assertIn(f"multipass shell {name}", stdout.getvalue())
        self.assertIn(f"multipass delete {name}", stdout.getvalue())


class PrerequisiteTests(unittest.TestCase):
    def test_missing_multipass_reports_how_to_install_it(self):
        stderr = io.StringIO()
        with patch.object(runner.shutil, "which", return_value=None), contextlib.redirect_stderr(stderr):
            result = runner.main()
        self.assertEqual(result, 1)
        self.assertIn("Multipass", stderr.getvalue())
        self.assertIn("install", stderr.getvalue().lower())
        self.assertIn("PATH", stderr.getvalue())


if __name__ == "__main__":
    unittest.main()
