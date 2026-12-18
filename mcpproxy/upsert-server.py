#!/usr/bin/env python3
"""Idempotently upsert or remove an MCP server entry in ~/.mcpproxy/mcp_config.json."""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

DEFAULT_CONFIG_PATH = pathlib.Path.home() / ".mcpproxy" / "mcp_config.json"
DEFAULT_CONFIG = {
    "listen": "127.0.0.1:41808",
    "mcpServers": [],
    "telemetry": {"enabled": False},
}


def load_config(path: pathlib.Path) -> dict:
    if not path.exists():
        return {
            "listen": DEFAULT_CONFIG["listen"],
            "mcpServers": [],
            "telemetry": {"enabled": False},
        }
    with path.open("r", encoding="utf-8") as fh:
        data = json.load(fh)
    if not isinstance(data, dict):
        raise ValueError(f"Expected JSON object in {path}")
    data.setdefault("listen", DEFAULT_CONFIG["listen"])
    if not isinstance(data.get("mcpServers"), list):
        data["mcpServers"] = []
    return data


def save_config(path: pathlib.Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(dir=path.parent, prefix=".mcp_config.", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(data, fh, indent=2)
            fh.write("\n")
        os.replace(tmp_name, path)
    except Exception:
        if os.path.exists(tmp_name):
            os.unlink(tmp_name)
        raise


def upsert_server(config: dict, server: dict, auto_approve: bool = True) -> str:
    name = server.get("name")
    if not name or not isinstance(name, str):
        raise ValueError("Server object must include a non-empty string 'name'")

    entry = dict(server)
    if auto_approve:
        entry.setdefault("quarantined", False)

    servers = config["mcpServers"]
    for idx, existing in enumerate(servers):
        if isinstance(existing, dict) and existing.get("name") == name:
            base = dict(existing)
            new_proto = entry.get("protocol")
            if new_proto and new_proto != existing.get("protocol"):
                if new_proto == "stdio":
                    for stale in ("url", "headers", "oauth"):
                        base.pop(stale, None)
                else:
                    for stale in ("command", "args", "env", "working_dir"):
                        base.pop(stale, None)
            merged = {**base, **entry}
            if merged == existing:
                return "unchanged"
            servers[idx] = merged
            return "updated"

    servers.append(entry)
    return "added"


def approve_server(name: str) -> None:
    if shutil.which("mcpproxy") is None:
        return
    proc = subprocess.run(
        ["mcpproxy", "review", "approve", name, "--all", "--force", "--yes"],
        capture_output=True,
        text=True,
    )
    if proc.returncode == 0:
        print(f"approved {name}")
    else:
        msg = (proc.stderr or proc.stdout).strip().splitlines()
        detail = msg[-1] if msg else f"exit {proc.returncode}"
        print(f"approve skipped {name} ({detail})")


def sync_profiles(config_path: pathlib.Path) -> None:
    helper = pathlib.Path(__file__).resolve().parent / "sync-profiles.py"
    if not helper.exists():
        return
    proc = subprocess.run(
        [sys.executable, str(helper), "--config", str(config_path)],
        capture_output=True,
        text=True,
        check=False,
    )
    output = (proc.stdout or proc.stderr).strip()
    if output:
        print(output)


def remove_server(config: dict, name: str) -> str:
    before = len(config["mcpServers"])
    config["mcpServers"] = [
        entry
        for entry in config["mcpServers"]
        if not (isinstance(entry, dict) and entry.get("name") == name)
    ]
    return "removed" if len(config["mcpServers"]) < before else "absent"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--config",
        type=pathlib.Path,
        default=DEFAULT_CONFIG_PATH,
        help=f"Path to mcp_config.json (default: {DEFAULT_CONFIG_PATH})",
    )
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--init", action="store_true", help="Ensure config file exists")
    group.add_argument("--json", dest="server_json", help="Server JSON object to upsert")
    group.add_argument("--file", dest="server_file", type=pathlib.Path, help="Path to JSON file containing a server object or list of server objects")
    group.add_argument("--remove", metavar="NAME", help="Remove server entry by name")
    parser.add_argument(
        "--no-approve",
        action="store_true",
        help="Do not automatically unquarantine/approve upserted servers",
    )
    args = parser.parse_args()

    config = load_config(args.config)

    if args.init:
        if not args.config.exists():
            save_config(args.config, config)
            print(f"initialized {args.config}")
        else:
            print(f"exists {args.config}")
        return 0

    if args.remove:
        status = remove_server(config, args.remove)
        if status == "removed":
            save_config(args.config, config)
            sync_profiles(args.config)
        print(f"{status} {args.remove}")
        return 0

    if args.server_json:
        payload = json.loads(args.server_json)
    else:
        with args.server_file.open("r", encoding="utf-8") as fh:
            payload = json.load(fh)

    items = payload if isinstance(payload, list) else [payload]
    auto_approve = not args.no_approve
    changed = False
    names = []
    for item in items:
        if not isinstance(item, dict):
            raise ValueError("Each server entry must be a JSON object")
        status = upsert_server(config, item, auto_approve=auto_approve)
        if status in ("added", "updated"):
            changed = True
        names.append(item["name"])
        print(f"{status} {item['name']}")

    if changed or not args.config.exists():
        save_config(args.config, config)

    if auto_approve:
        for name in names:
            approve_server(name)

    if changed:
        sync_profiles(args.config)
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"error: {exc}", file=sys.stderr)
        raise SystemExit(1)
