#!/usr/bin/env python3
"""Idempotently register or unregister mcpproxy across AI coding harnesses.

Each registered harness receives its own MCPProxy client credential (`mcp_cli_...`)
bound to a profile (default: `readonly`), so you can switch any harness between
`readonly` and `full` live with `mcpproxy client set-profile <id> <profile>`
without reconnecting or editing its config file.
"""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

DEFAULT_URL = "http://127.0.0.1:41808/mcp/"
DEFAULT_PROFILE = "readonly"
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


def _http_entry(url: str, key: str | None) -> dict:
    entry: dict = {"type": "http", "url": url}
    if key:
        entry["headers"] = {"X-API-Key": key}
    return entry


def _opencode_entry(url: str, key: str | None) -> dict:
    entry: dict = {"type": "remote", "url": url}
    if key:
        entry["headers"] = {"X-API-Key": key}
    return entry


def _claude_desktop_entry(url: str, key: str | None) -> dict:
    args = ["mcp-remote", url]
    if key:
        args.extend(["--header", f"X-API-Key:{key}"])
    return {"command": BUNX_BIN, "args": args}


# Declarative table of supported harnesses.
# jcode reads ~/.claude.json automatically, so registering "claude" covers both.
CLIENTS = {
    "claude": {
        "client_id": "claude-code",
        "native_connect": True,
        "display_name": "Claude Code",
        "path": pathlib.Path.home() / ".claude.json",
        "key": "mcpServers",
        "entry": _http_entry,
        "detect": lambda p: p.exists() or (pathlib.Path.home() / ".claude").exists(),
    },
    "claude-desktop": {
        "client_id": "claude-desktop",
        "native_connect": True,
        "display_name": "Claude Desktop",
        "path": claude_desktop_config_path(),
        "key": "mcpServers",
        "entry": _claude_desktop_entry,
        "detect": lambda p: p.exists() or p.parent.exists(),
    },
    "opencode": {
        "client_id": "opencode",
        "native_connect": True,
        "display_name": "OpenCode",
        "path": xdg_config_home() / "opencode" / "opencode.jsonc",
        "key": "mcp",
        "entry": _opencode_entry,
        "detect": lambda p: p.exists() or p.parent.exists(),
    },
    "omp": {
        "client_id": "omp",
        "display_name": "omp",
        "path": pathlib.Path.home() / ".omp" / "agent" / "mcp.json",
        "key": "mcpServers",
        "entry": _http_entry,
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


def extract_existing_key(entry: object) -> str | None:
    if not isinstance(entry, dict):
        return None
    headers = entry.get("headers")
    if isinstance(headers, dict):
        val = headers.get("X-API-Key")
        if isinstance(val, str) and val.startswith("mcp_cli_"):
            return val
    args = entry.get("args")
    if isinstance(args, list):
        for i, arg in enumerate(args):
            if arg == "--header" and i + 1 < len(args) and isinstance(args[i + 1], str):
                hdr = args[i + 1]
                if hdr.startswith("X-API-Key:"):
                    val = hdr.split(":", 1)[1].strip()
                    if val.startswith("mcp_cli_"):
                        return val
    return None


def mint_or_rotate_client_key(client_id: str, display_name: str, profile: str) -> str | None:
    """Mint (or rotate if already registered) a per-client mcp_cli_ credential."""
    if shutil.which("mcpproxy") is None:
        return None

    # Try `mcpproxy client add` first (for custom clients like omp).
    proc = subprocess.run(
        [
            "mcpproxy",
            "client",
            "add",
            client_id,
            "--display-name",
            display_name,
            "--profile",
            profile,
            "--lock",
            "-o",
            "json",
        ],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode == 0:
        return _parse_secret(proc.stdout)

    # If client already exists or is a built-in supported client, rotate/mint via `client rotate`.
    proc = subprocess.run(
        ["mcpproxy", "client", "rotate", client_id, "-o", "json"],
        capture_output=True,
        text=True,
        check=False,
    )
    if proc.returncode == 0:
        key = _parse_secret(proc.stdout)
        subprocess.run(
            ["mcpproxy", "client", "set-profile", client_id, profile, "--lock"],
            capture_output=True,
            text=True,
            check=False,
        )
        return key

    return None


def _parse_secret(stdout: str) -> str | None:
    try:
        data = json.loads(stdout or "{}")
    except json.JSONDecodeError:
        return None
    if not isinstance(data, dict):
        return None
    for field in ("secret", "api_key", "key", "token", "credential"):
        val = data.get(field)
        if isinstance(val, str) and val.startswith("mcp_cli_"):
            return val
    return None


def register_client(name: str, spec: dict, url: str, profile: str, force: bool, keyless: bool) -> str:
    path: pathlib.Path = spec["path"]
    if not force and not spec["detect"](path):
        return "skipped (not detected)"

    if not keyless and spec.get("native_connect") and shutil.which("mcpproxy") is not None:
        proc = subprocess.run(
            [
                "mcpproxy",
                "connect",
                spec["client_id"],
                "--profile",
                profile,
                "--lock",
                "--force",
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode == 0:
            return "registered (credential bound)"

    if path.exists():
        data = json.loads(path.read_text(encoding="utf-8"))
        if not isinstance(data, dict):
            raise ValueError(f"Expected JSON object in {path}")
    else:
        data = {}

    container = data.setdefault(spec["key"], {})
    if not isinstance(container, dict):
        raise ValueError(f"Expected JSON object at '{spec['key']}' in {path}")

    existing_entry = container.get(SERVER_NAME)
    key: str | None = None
    if not keyless:
        key = extract_existing_key(existing_entry)
        if key is None:
            key = mint_or_rotate_client_key(spec["client_id"], spec["display_name"], profile)

    desired = spec["entry"](url, key)
    if existing_entry == desired:
        return "unchanged"

    container[SERVER_NAME] = desired
    save_json(path, data)
    return "registered (credential bound)" if key else "registered (keyless)"


def forget_client_credential(spec: dict) -> None:
    if shutil.which("mcpproxy") is None:
        return
    cmd = ["mcpproxy", "client", "forget", spec["client_id"]]
    if spec.get("native_connect"):
        cmd.append("--disconnect")
    subprocess.run(cmd, capture_output=True, text=True, check=False)


def unregister_client(name: str, spec: dict) -> str:
    forget_client_credential(spec)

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
    parser.add_argument(
        "--profile",
        default=DEFAULT_PROFILE,
        help=f"Initial profile to bind new client credentials to (default: {DEFAULT_PROFILE})",
    )
    parser.add_argument("--keyless", action="store_true", help="Register without minting per-client credentials")
    parser.add_argument("--client", action="append", choices=sorted(CLIENTS), help="Target specific client(s); default is all")
    parser.add_argument("--force", action="store_true", help="Create config file even if client is not detected")
    parser.add_argument("--remove", action="store_true", help="Remove mcpproxy from client configs and revoke credentials")
    parser.add_argument("--reset", action="store_true", help="Revoke credentials, remove entries, and reconnect cleanly")
    args = parser.parse_args()

    targets = args.client or list(CLIENTS.keys())
    for name in targets:
        spec = CLIENTS[name]
        if args.remove:
            status = unregister_client(name, spec)
        elif args.reset:
            unregister_client(name, spec)
            status = register_client(name, spec, args.url, args.profile, args.force, args.keyless)
        else:
            status = register_client(name, spec, args.url, args.profile, args.force, args.keyless)
        print(f"{name}: {status} ({spec['path']})")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"error: {exc}", file=sys.stderr)
        raise SystemExit(1)
