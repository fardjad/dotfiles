#!/usr/bin/env python3
"""Idempotently register or unregister mcpproxy across AI coding harnesses."""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import shutil
import sys
import tempfile

DEFAULT_URL = "http://127.0.0.1:41808/mcp/"
SERVER_NAME = "mcpproxy"


def xdg_config_home() -> pathlib.Path:
    return pathlib.Path(os.environ.get("XDG_CONFIG_HOME", str(pathlib.Path.home() / ".config")))


def resolve_bunx() -> str:
    mise_data = os.environ.get("MISE_DATA_DIR")
    if mise_data:
        shim = pathlib.Path(mise_data) / "shims" / "bunx"
    else:
        xdg_data = pathlib.Path(os.environ.get("XDG_DATA_HOME", str(pathlib.Path.home() / ".local" / "share")))
        shim = xdg_data / "mise" / "shims" / "bunx"
    if shim.exists():
        return str(shim)
    return shutil.which("bunx") or str(shim)


BUNX_BIN = resolve_bunx()


def claude_desktop_config_path() -> pathlib.Path:
    if sys.platform == "darwin":
        return pathlib.Path.home() / "Library" / "Application Support" / "Claude" / "claude_desktop_config.json"
    return xdg_config_home() / "Claude" / "claude_desktop_config.json"

# Declarative table of supported harnesses.
# jcode reads ~/.claude.json automatically, so registering "claude" covers both.
CLIENTS = {
    "claude": {
        "path": pathlib.Path.home() / ".claude.json",
        "key": "mcpServers",
        "entry": lambda url: {"type": "http", "url": url},
        "detect": lambda p: p.exists() or (pathlib.Path.home() / ".claude").exists(),
    },
    "claude-desktop": {
        "path": claude_desktop_config_path(),
        "key": "mcpServers",
        "entry": lambda url: {"command": BUNX_BIN, "args": ["mcp-remote", url]},
        "detect": lambda p: p.exists() or p.parent.exists(),
    },
    "opencode": {
        "path": xdg_config_home() / "opencode" / "opencode.json",
        "key": "mcp",
        "entry": lambda url: {"type": "remote", "url": url},
        "detect": lambda p: p.exists() or p.parent.exists(),
    },
    "omp": {
        "path": pathlib.Path.home() / ".omp" / "agent" / "mcp.json",
        "key": "mcpServers",
        "entry": lambda url: {"type": "http", "url": url},
        "detect": lambda p: p.exists() or p.parent.exists(),
    },
}


def save_json(path: pathlib.Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(dir=path.parent, prefix=f".{path.name}.", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(data, fh, indent=2)
            fh.write("\n")
        os.replace(tmp_name, path)
    except Exception:
        if os.path.exists(tmp_name):
            os.unlink(tmp_name)
        raise


def register_client(name: str, spec: dict, url: str, force: bool) -> str:
    path: pathlib.Path = spec["path"]
    if not force and not spec["detect"](path):
        return "skipped (not detected)"

    if path.exists():
        data = json.loads(path.read_text(encoding="utf-8"))
        if not isinstance(data, dict):
            raise ValueError(f"Expected JSON object in {path}")
    else:
        data = {}

    container = data.setdefault(spec["key"], {})
    if not isinstance(container, dict):
        raise ValueError(f"Expected JSON object at '{spec['key']}' in {path}")

    desired = spec["entry"](url)
    if container.get(SERVER_NAME) == desired:
        return "unchanged"

    container[SERVER_NAME] = desired
    save_json(path, data)
    return "registered"


def unregister_client(name: str, spec: dict) -> str:
    path: pathlib.Path = spec["path"]
    if not path.exists():
        return "absent"

    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict):
        return "absent"

    container = data.get(spec["key"])
    if not isinstance(container, dict) or SERVER_NAME not in container:
        return "absent"

    del container[SERVER_NAME]
    save_json(path, data)
    return "removed"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--url", default=DEFAULT_URL, help=f"MCPProxy endpoint URL (default: {DEFAULT_URL})")
    parser.add_argument("--client", action="append", choices=sorted(CLIENTS), help="Target specific client(s); default is all")
    parser.add_argument("--force", action="store_true", help="Create config file even if client is not detected")
    parser.add_argument("--remove", action="store_true", help="Remove mcpproxy from client configs")
    args = parser.parse_args()

    targets = args.client or list(CLIENTS.keys())
    for name in targets:
        spec = CLIENTS[name]
        if args.remove:
            status = unregister_client(name, spec)
        else:
            status = register_client(name, spec, args.url, args.force)
        print(f"{name}: {status} ({spec['path']})")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"error: {exc}", file=sys.stderr)
        raise SystemExit(1)
