#!/usr/bin/env python3
"""Idempotently sync MCPProxy profiles from profiles.json."""

from __future__ import annotations

import argparse
import json
import pathlib
import shutil
import subprocess
import sys

SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
DEFAULT_CONFIG_PATH = pathlib.Path.home() / ".mcpproxy" / "mcp_config.json"
DEFAULT_PROFILES_PATH = SCRIPT_DIR / "profiles.json"

SCALAR_FLAGS = (
    ("title", "--title"),
    ("description", "--description"),
    ("max_tier", "--max-tier"),
    ("unannotated", "--unannotated"),
    ("code_execution", "--code-execution"),
    ("management_tools", "--management-tools"),
    ("tool_response_limit", "--tool-response-limit"),
)

LIST_FLAGS = (
    ("allow", "--allow"),
    ("deny", "--deny"),
    ("switchable_to", "--switchable-to"),
)


def load_server_names(config_path: pathlib.Path) -> list[str]:
    if not config_path.exists():
        return []
    with config_path.open("r", encoding="utf-8") as fh:
        data = json.load(fh)
    servers = data.get("mcpServers", []) if isinstance(data, dict) else []
    names: list[str] = []
    seen: set[str] = set()
    for entry in servers:
        if isinstance(entry, dict):
            name = entry.get("name")
            if isinstance(name, str) and name and name not in seen:
                seen.add(name)
                names.append(name)
    return names


def existing_profiles() -> set[str] | None:
    proc = subprocess.run(
        ["mcpproxy", "profile", "list", "-o", "json"],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode != 0:
        return None
    data = json.loads(proc.stdout or "{}")
    items = data.get("profiles", []) if isinstance(data, dict) else []
    return {
        item["name"]
        for item in items
        if isinstance(item, dict) and isinstance(item.get("name"), str)
    }


def build_flags(profile: dict, all_servers: list[str]) -> list[str]:
    servers_spec = profile.get("servers", "*")
    if servers_spec == "*":
        servers = all_servers
    elif isinstance(servers_spec, list):
        servers = [str(s) for s in servers_spec if s]
    else:
        raise ValueError(f"Profile {profile.get('name')!r} has invalid 'servers' field")

    flags: list[str] = ["--servers", ",".join(servers)]
    for key, flag in SCALAR_FLAGS:
        if key in profile and profile[key] is not None:
            flags.extend([flag, str(profile[key])])
    for key, flag in LIST_FLAGS:
        if key in profile and profile[key] is not None:
            val = profile[key]
            joined = ",".join(str(v) for v in val) if isinstance(val, list) else str(val)
            flags.extend([flag, joined])
    return flags


def sync_profiles(profiles_path: pathlib.Path, config_path: pathlib.Path) -> int:
    if shutil.which("mcpproxy") is None:
        print("profile sync skipped (mcpproxy not in PATH)")
        return 0

    existing = existing_profiles()
    if existing is None:
        print("profile sync skipped (mcpproxy daemon not reachable)")
        return 0

    with profiles_path.open("r", encoding="utf-8") as fh:
        profiles = json.load(fh)
    if not isinstance(profiles, list):
        raise ValueError(f"Expected JSON array in {profiles_path}")

    all_servers = load_server_names(config_path)

    for profile in profiles:
        if not isinstance(profile, dict) or not profile.get("name"):
            raise ValueError("Each profile entry must be a JSON object with a 'name'")
        name = str(profile["name"])
        action = "update" if name in existing else "create"
        cmd = ["mcpproxy", "profile", action, name, *build_flags(profile, all_servers)]
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
        if proc.returncode != 0:
            detail = (proc.stderr or proc.stdout).strip()
            raise RuntimeError(f"mcpproxy profile {action} {name} failed: {detail}")
        print(f"{action}d profile {name}")

    if any(p.get("name") == "readonly" for p in profiles):
        proc = subprocess.run(
            ["mcpproxy", "profile", "anonymous", "readonly"],
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode != 0:
            detail = (proc.stderr or proc.stdout).strip()
            raise RuntimeError(f"mcpproxy profile anonymous readonly failed: {detail}")

    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--profiles",
        type=pathlib.Path,
        default=DEFAULT_PROFILES_PATH,
        help=f"Path to profiles.json (default: {DEFAULT_PROFILES_PATH})",
    )
    parser.add_argument(
        "--config",
        type=pathlib.Path,
        default=DEFAULT_CONFIG_PATH,
        help=f"Path to mcp_config.json (default: {DEFAULT_CONFIG_PATH})",
    )
    args = parser.parse_args()
    return sync_profiles(args.profiles, args.config)


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"error: {exc}", file=sys.stderr)
        raise SystemExit(1)
