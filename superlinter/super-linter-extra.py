#!/usr/bin/env python3
"""Run additional offline checks against the current workspace snapshot."""

from __future__ import annotations

import os
import subprocess
import sys
import tempfile
from pathlib import Path

import tomllib


def load_config(path: Path) -> tuple[set[Path], dict[str, str]]:
    with path.open("rb") as source:
        config = tomllib.load(source)

    def table(parent: dict, key: str) -> dict:
        value = parent.get(key)
        if not isinstance(value, dict):
            raise TypeError(f"{key} must be a table")
        return value

    def paths(parent: dict, key: str) -> list[Path]:
        value = parent.get(key)
        if not isinstance(value, list) or any(not isinstance(item, str) or not item or "\0" in item for item in value):
            raise ValueError(f"{key} must be an array of nonempty path strings")
        result = [Path(item) for item in value]
        if any(item.is_absolute() or ".." in item.parts for item in result):
            raise ValueError(f"{key} paths must be relative to the snapshot")
        return result

    lint_config = table(config, "lint")
    test_config = table(config, "test")
    environment = table(test_config, "environment")
    if any(
        not isinstance(key, str) or not key or "=" in key or "\0" in key or not isinstance(value, str) or "\0" in value
        for key, value in environment.items()
    ):
        raise ValueError("test.environment must contain valid string environment variables")
    return set(paths(lint_config, "additional_zsh_files")), environment


def snapshot_files() -> list[Path]:
    def fail(error: OSError) -> None:
        raise error

    files = []
    for root, directories, names in os.walk(".", followlinks=False, onerror=fail):
        directories[:] = sorted(
            name for name in directories if not name.startswith(".env") and not (Path(root) / name).is_symlink()
        )
        for name in sorted(names):
            if name.startswith(".env"):
                continue
            path = Path(root) / name
            if not path.is_symlink() and path.is_file():
                files.append(path)
    return files


def argument(path: Path) -> str:
    # The prefix prevents filenames beginning with '-' from becoming options.
    return f"./{path.as_posix()}"


def run(command: list[str], env: dict[str, str]) -> bool:
    print("+", " ".join(command), flush=True)
    try:
        result = subprocess.run(command, env=env, check=False)
    except OSError as error:
        print(f"{command[0]}: {error}", file=sys.stderr)
        return False
    if result.returncode:
        print(f"{command[0]} failed with exit status {result.returncode}", file=sys.stderr)
        return False
    return True


def lint(files: list[Path], env: dict[str, str], additional_zsh_files: set[Path]) -> bool:
    ok = True
    for path in files:
        if path.suffix == ".toml":
            try:
                with path.open("rb") as source:
                    tomllib.load(source)
            except (OSError, UnicodeDecodeError, tomllib.TOMLDecodeError) as error:
                print(f"{path}: {error}", file=sys.stderr)
                ok = False
        if (path.suffix == ".zsh" or path in additional_zsh_files) and not run(["zsh", "-n", argument(path)], env):
            ok = False
    return ok


def format_files(files: list[Path], env: dict[str, str], check: bool, additional_zsh_files: set[Path]) -> bool:
    ok = True
    toml_files = [argument(path) for path in files if path.suffix == ".toml"]
    if toml_files:
        command = ["taplo", "format"]
        if check:
            command.append("--check")
        if not run(command + toml_files, env):
            ok = False
    lua_files = [argument(path) for path in files if path.suffix == ".lua"]
    if lua_files:
        command = ["stylua"]
        if check:
            command.append("--check")
        if not run(command + lua_files, env):
            ok = False
    for path in files:
        if path in additional_zsh_files and not run(
            ["shfmt", "-ln", "zsh", "-i", "2", "-bn", "-ci", "-sr", "-d" if check else "-w", argument(path)], env
        ):
            ok = False
    return ok


def test(files: list[Path], env: dict[str, str], test_environment: dict[str, str]) -> bool:
    python_suites = [
        path
        for path in files
        if path.suffix == ".py" and (path.name.startswith("test") or path.name.endswith("_test.py"))
    ]
    shell_suites = [
        path
        for path in files
        if path.suffix == ".sh" and (path.name.startswith("test") or path.name.endswith("_test.sh"))
    ]
    ok = True
    if not python_suites:
        print("No Python test suites found", file=sys.stderr)
        ok = False
    if not shell_suites:
        print("No shell test suites found", file=sys.stderr)
        ok = False
    for suite in python_suites:
        command = ["python3", "-m", "unittest", "discover", "-s", argument(suite.parent), "-p", suite.name]
        if not run(command, env):
            ok = False
    for suite in shell_suites:
        if not run(["bash", argument(suite)], {**env, **test_environment}):
            ok = False
    return ok


def main() -> int:
    modes = {"lint", "format-check", "format", "test", "docs-check"}
    if len(sys.argv) != 3 or sys.argv[1] not in modes:
        print("Usage: dotfiles-lint-extra {lint|format-check|format|test|docs-check} CONFIG", file=sys.stderr)
        return 2

    try:
        additional_zsh_files, test_environment = load_config(Path(sys.argv[2]))
    except (OSError, TypeError, ValueError) as error:
        print(f"Invalid configuration {sys.argv[2]}: {error}", file=sys.stderr)
        return 2
    files = snapshot_files()
    mode = sys.argv[1]
    if mode in {"lint", "format-check", "format"}:
        missing = additional_zsh_files.difference(files)
        if missing:
            print(
                f"Additional Zsh files missing from snapshot: {', '.join(str(path) for path in sorted(missing))}",
                file=sys.stderr,
            )
            return 1
    # Keep test fixtures, caches and home-relative configuration inside the snapshot.
    with tempfile.TemporaryDirectory(prefix=".lint-extra-", dir=".") as directory:
        env = {
            key: value
            for key, value in os.environ.items()
            if not key.startswith(("XDG_", "MISE_")) and key not in {"PYTHONPATH", "PYTHONHOME"}
        }
        env.update(
            HOME=os.path.abspath(directory),
            TMPDIR=os.path.abspath(directory),
            PYTHONDONTWRITEBYTECODE="1",
            PYTHONNOUSERSITE="1",
            GIT_CONFIG_NOSYSTEM="1",
        )
        if mode == "lint":
            ok = lint(files, env, additional_zsh_files)
        elif mode in {"format-check", "format"}:
            ok = format_files(files, env, mode == "format-check", additional_zsh_files)
        elif mode == "test":
            ok = test(files, env, test_environment)
        else:
            ok = run(["zensical", "build", "--clean", "--strict"], env)
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
