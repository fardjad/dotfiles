import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

import tomllib

MODULE = Path(__file__).resolve().parent
PLUGINS = ("docker-compose", "docker-buildx")


class DockerPluginsTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name).resolve()
        self.home = self.root / "home"
        self.home.mkdir()
        self.plugins = self.root / "docker-config" / "cli-plugins"
        self.plugins.mkdir(parents=True)
        self.installs = self.root / "custom-installs"
        self.fake_plugins = self.root / "selected"
        self.fake_plugins.mkdir()
        self.bin = self.root / "bin"
        self.bin.mkdir()
        mise = self.bin / "mise"
        mise.write_text(
            "#!/usr/bin/env bash\n"
            "set -e\n"
            'if [ "${1:-}" = -C ]; then shift 2; fi\n'
            'if [ "${1:-}" = --yes ]; then shift; fi\n'
            'case "${1:-}" in\n'
            "  install|ls|uninstall) exit 0 ;;\n"
            '  which) printf "%s/%s\\n" "$FAKE_PLUGINS" "$2" ;;\n'
            '  exec) shift; [ "$1" = -- ]; shift; '
            'if [ "$*" = "docker info" ]; then exit 0; fi; '
            'plugin="$1"; shift; exec "$FAKE_PLUGINS/$plugin" "$@" ;;\n'
            "  *) exit 1 ;;\n"
            "esac\n"
        )
        mise.chmod(0o755)
        for plugin in PLUGINS:
            binary = self.fake_plugins / plugin
            binary.write_text('#!/bin/sh\nprintf "%s\\n" "new version: $*"\n')
            binary.chmod(0o755)
        self.config = self.root / "mise" / "conf.d" / "docker.toml"
        self.config.parent.mkdir(parents=True)
        self.config.symlink_to(os.path.relpath(MODULE / "mise.toml", self.config.parent))
        self.env = {
            **os.environ,
            "HOME": str(self.home),
            "PATH": f"{self.bin}:{os.defpath}",
            "DOCKER_CONFIG": str(self.plugins.parent),
            "MISE_CONFIG_DIR": str(self.config.parent.parent),
            "MISE_DATA_DIR": str(self.root / "mise-data"),
            "MISE_INSTALLS_DIR": str(self.installs),
            "XDG_STATE_HOME": str(self.root / "state"),
            "FAKE_PLUGINS": str(self.fake_plugins),
        }
        for key in ("MISE_CONFIG_FILE", "MISE_GLOBAL_CONFIG_FILE", "MISE_SYSTEM_CONFIG_FILE"):
            self.env.pop(key, None)
        with (MODULE / "mise.toml").open("rb") as file:
            self.tools = tomllib.load(file)["tools"]

    def run_update_hook(self, plugin):
        hook = self.tools[plugin]["postinstall"]
        subprocess.run(
            ["sh", "-c", hook["run"]],
            check=True,
            env={**self.env, "MISE_CONFIG_FILE": str(self.config), "MISE_TOOL_NAME": "unrelated"},
        )

    def test_upgrade_migrates_legacy_links_and_survives_pruning(self):
        for plugin, middle in (("docker-compose", "bin"), ("docker-buildx", ".mise-bins")):
            with self.subTest(plugin=plugin):
                old = self.installs / f"github-{plugin}" / "1.0.0" / middle / plugin
                old.parent.mkdir(parents=True)
                old.write_text("old version\n")
                link = self.plugins / plugin
                link.symlink_to(old)
                self.run_update_hook(plugin)
                self.assertEqual(os.readlink(link), str(MODULE / "plugin.sh"))
                shutil.rmtree(old.parents[1])
                result = subprocess.run(
                    [str(link), "docker-cli-plugin-metadata"],
                    check=True,
                    capture_output=True,
                    text=True,
                    env=self.env,
                )
                self.assertEqual(result.stdout, "new version: docker-cli-plugin-metadata\n")

    def test_upgrade_migrates_a_dangling_legacy_link(self):
        link = self.plugins / "docker-compose"
        link.symlink_to(self.installs / "docker-compose" / "1.0.0" / "docker-compose")
        self.run_update_hook("docker-compose")
        self.assertEqual(os.readlink(link), str(MODULE / "plugin.sh"))

    def test_updates_preserve_unmanaged_destinations(self):
        compose = self.plugins / "docker-compose"
        buildx = self.plugins / "docker-buildx"
        compose.write_text("user plugin\n")
        buildx.symlink_to(self.root / "missing-user-plugin")
        for plugin in PLUGINS:
            self.run_update_hook(plugin)
        self.assertEqual(compose.read_text(), "user plugin\n")
        self.assertEqual(os.readlink(buildx), str(self.root / "missing-user-plugin"))
        buildx.unlink()
        buildx.symlink_to(self.installs / "github-docker-buildx" / "user" / "nested" / "docker-buildx")
        self.run_update_hook("docker-buildx")
        self.assertEqual(
            os.readlink(buildx), str(self.installs / "github-docker-buildx" / "user" / "nested" / "docker-buildx")
        )
        buildx.unlink()
        self.run_update_hook("docker-buildx")
        self.assertFalse(buildx.exists())
        self.assertFalse(buildx.is_symlink())

    def test_install_and_uninstall_stable_plugin_links(self):
        # Start without the module config link so the installer creates it itself.
        self.config.unlink()
        subprocess.run(["bash", str(MODULE / "install.sh")], check=True, env=self.env)
        for plugin in PLUGINS:
            link = self.plugins / plugin
            self.assertEqual(os.readlink(link), str(MODULE / "plugin.sh"))
            result = subprocess.run([str(link), "version"], check=True, capture_output=True, text=True, env=self.env)
            self.assertEqual(result.stdout, "new version: version\n")
        subprocess.run(["bash", str(MODULE / "uninstall.sh")], check=True, env=self.env)
        for plugin in PLUGINS:
            self.assertFalse((self.plugins / plugin).is_symlink())


if __name__ == "__main__":
    unittest.main()
