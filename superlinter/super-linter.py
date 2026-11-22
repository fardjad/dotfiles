#!/usr/bin/env python3
"""Run Super-Linter against a filtered snapshot of the working tree."""

from __future__ import annotations

import hashlib
import os
import shutil
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

import tomllib

ROOT = Path(__file__).resolve().parent.parent
CONFIG_PATH = Path(__file__).resolve().with_name("config.toml").relative_to(ROOT)
FORMATTERS = (
    "MARKDOWN_PRETTIER",
    "JSON_PRETTIER",
    "JSONC_PRETTIER",
    "YAML_PRETTIER",
    "SHELL_SHFMT",
    "PYTHON_RUFF_FORMAT",
)
LINTERS = (
    "BASH",
    "BASH_EXEC",
    "PYTHON_RUFF",
    "LUA",
    "JSON",
    "JSONC",
    "YAML",
    "MARKDOWN",
    "GITHUB_ACTIONS",
    "GITHUB_ACTIONS_ZIZMOR",
    "DOCKERFILE_HADOLINT",
    "GIT_MERGE_CONFLICT_MARKERS",
    "GITLEAKS",
    "SPELL_CODESPELL",
)
FIXABLE_LINTERS = ("PYTHON_RUFF", "MARKDOWN")


def container_runtime() -> str:
    configured = os.environ.get("CONTAINER_RUNTIME")
    if configured:
        return configured
    for runtime in ("docker", "podman"):
        if not shutil.which(runtime):
            continue
        result = subprocess.run([runtime, "info"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        if result.returncode == 0:
            return runtime
    raise RuntimeError("No running Docker or Podman engine; set CONTAINER_RUNTIME to select one")


def build_image(runtime: str, *, refresh: bool = False) -> str:
    directory = Path(__file__).resolve().parent
    dockerfile = directory / "Dockerfile"
    helper = directory / "super-linter-extra.py"
    digest = hashlib.sha256(dockerfile.read_bytes() + b"\0" + helper.read_bytes()).hexdigest()[:16]
    image = f"localhost/dotfiles-super-linter:{digest}"
    result = subprocess.run(
        [runtime, "image", "inspect", image], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False
    )
    if result.returncode == 0 and not refresh:
        return image
    with tempfile.TemporaryDirectory(prefix="dotfiles-linter-build-") as directory:
        context = Path(directory)
        shutil.copyfile(dockerfile, context / "Dockerfile")
        shutil.copyfile(helper, context / "super-linter-extra.py")
        command = [runtime, "build", "--pull", "--platform=linux/amd64", "--tag", image]
        if refresh:
            command.append("--no-cache")
        if Path(runtime).name == "docker":
            command.append("--load")
        subprocess.run([*command, str(context)], check=True)
    return image


def eligible_files(root: Path, *, exclude: tuple[str, ...] = ()) -> list[Path]:
    result = subprocess.run(
        ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
        cwd=root,
        check=True,
        stdout=subprocess.PIPE,
    )
    excluded_paths = tuple(Path(path) for path in exclude)
    files = []
    for name in sorted(set(result.stdout.split(b"\0")) - {b""}):
        path = Path(os.fsdecode(name))
        if any(part.startswith(".env") for part in path.parts):
            continue
        if any(path.is_relative_to(excluded) for excluded in excluded_paths):
            continue
        # Do not follow symlinks, including a replaced parent directory.
        if any((root.joinpath(*path.parts[:index])).is_symlink() for index in range(1, len(path.parts) + 1)):
            continue
        try:
            if not stat.S_ISREG((root / path).stat().st_mode):
                continue
        except FileNotFoundError:
            continue
        files.append(path)
    return files


def snapshot(root: Path, base: Path, workspace: Path, files: list[Path]) -> None:
    for path in files:
        for destination in (base / path, workspace / path):
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(root / path, destination)


def apply_changes(root: Path, base: Path, workspace: Path, files: list[Path]) -> None:
    changed = []
    for path in files:
        original = base / path
        updated = workspace / path
        if not updated.is_file() or updated.is_symlink():
            continue
        before = original.read_bytes()
        after = updated.read_bytes()
        if before == after:
            continue
        current = root / path
        if any((root.joinpath(*path.parts[:index])).is_symlink() for index in range(1, len(path.parts) + 1)):
            raise RuntimeError(f"Refusing to replace a symlink: {path}")
        if not current.is_file() or current.read_bytes() != before:
            raise RuntimeError(f"File changed while Super-Linter was running: {path}")
        changed.append((current, after))
    for path, content in changed:
        path.write_bytes(content)
        print(f"Updated {path.relative_to(root)}")


def run(mode: str) -> int:
    if mode not in {"build", "format-check", "format", "lint", "check", "fix", "test", "docs-check"}:
        raise ValueError(f"Unknown mode: {mode}")
    runtime = container_runtime()
    image = build_image(runtime, refresh=mode == "build")
    if mode == "build":
        print(f"Container image ready: {image}")
        return 0

    fix_enabled = mode in {"format", "fix"}
    if mode == "fix":
        phases = [(FIXABLE_LINTERS, FIXABLE_LINTERS), (FORMATTERS, FORMATTERS), (LINTERS, ())]
    elif mode in {"test", "docs-check"}:
        phases = []
    else:
        validators = (FORMATTERS if mode != "lint" else ()) + (LINTERS if mode in {"lint", "check"} else ())
        phases = [(validators, FORMATTERS if mode == "format" else ())]
    extra_modes = {
        "format-check": ("format-check",),
        "format": ("format",),
        "lint": ("lint",),
        "check": ("lint", "format-check"),
        "fix": ("lint",),
        "test": ("test",),
        "docs-check": ("docs-check",),
    }[mode]
    if any(ROOT.joinpath(*CONFIG_PATH.parts[:index]).is_symlink() for index in range(1, len(CONFIG_PATH.parts) + 1)):
        raise RuntimeError(f"Refusing to read a symlink: {CONFIG_PATH}")
    with (ROOT / CONFIG_PATH).open("rb") as source:
        config = tomllib.load(source)
    exclude = () if mode in {"test", "docs-check"} else tuple(config["lint"]["exclude"])
    files = eligible_files(ROOT, exclude=exclude)
    if CONFIG_PATH not in files:
        raise RuntimeError(f"Configuration file is not eligible for snapshot: {CONFIG_PATH}")
    with tempfile.TemporaryDirectory(prefix="dotfiles-super-linter-") as directory:
        base = Path(directory) / "base"
        workspace = Path(directory) / "workspace"
        workspace.mkdir()
        snapshot(ROOT, base, workspace, files)
        command = [
            runtime,
            "run",
            "--rm",
            "--platform=linux/amd64",
            "--network=none",
            "-v",
            f"{workspace}:/tmp/lint",
        ]
        linter_environment = (
            "RUN_LOCAL=true",
            "SHELL=/bin/bash",
            "LOG_LEVEL=NOTICE",
            "USE_FIND_ALGORITHM=true",
            "VALIDATE_ALL_CODEBASE=true",
            "BASH_EXEC_IGNORE_LIBRARIES=true",
            "ZIZMOR_OFFLINE=true",
        )
        status = 0

        def run_extra(extra_mode: str) -> int:
            return subprocess.run(
                [
                    *command,
                    "--workdir=/tmp/lint",
                    "--entrypoint=python3",
                    image,
                    "/usr/local/bin/dotfiles-lint-extra",
                    extra_mode,
                    CONFIG_PATH.as_posix(),
                ],
                check=False,
            ).returncode

        if mode == "fix":
            status = run_extra("format")
        for validators, fixes in phases:
            options = []
            for setting in linter_environment:
                options.extend(("-e", setting))
            for validator in validators:
                options.extend(("-e", f"VALIDATE_{validator}=true"))
            for formatter in fixes:
                options.extend(("-e", f"FIX_{formatter}=true"))
            result = subprocess.run([*command, *options, image], check=False)
            if result.returncode and not status:
                status = result.returncode
        for extra_mode in extra_modes:
            result = run_extra(extra_mode)
            if result and not status:
                status = result
        if fix_enabled:
            apply_changes(ROOT, base, workspace, files)
        return status


if __name__ == "__main__":
    try:
        raise SystemExit(run(sys.argv[1]))
    except (IndexError, OSError, RuntimeError, subprocess.CalledProcessError, ValueError) as error:
        print(f"Super-Linter: {error}", file=sys.stderr)
        raise SystemExit(1)
