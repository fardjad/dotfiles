# mcpproxy

[MCPProxy](https://mcpproxy.app) is a local proxy that federates multiple Model Context Protocol (MCP) servers behind a single HTTP endpoint (`http://127.0.0.1:41808/mcp/`), with an embedded web UI at `http://127.0.0.1:41808/ui/`.

## Background service

Installing this module starts `mcpproxy serve` automatically at login:

- **macOS:** user LaunchAgent at `~/Library/LaunchAgents/com.mcpproxy.serve.plist`, with logs in `~/.mcpproxy/launchd.stdout.log` and `~/.mcpproxy/launchd.stderr.log`.
- **Linux:** user systemd unit at `~/.config/systemd/user/mcpproxy.service` (when `systemctl --user` is available).

Uninstalling the module stops and removes the service.

## Client registration

The installer registers `mcpproxy` (`http://127.0.0.1:41808/mcp/`) in each detected AI coding harness using `mcpproxy/register-clients.py`:

- **Claude Code** (`~/.claude.json`) — also inherited automatically by **jcode**
- **Claude Desktop** (`~/Library/Application Support/Claude/claude_desktop_config.json`, via `mcp-remote`)
- **OpenCode** (`~/.config/opencode/opencode.json`)
- **omp** (`~/.omp/agent/mcp.json`)

To re-run client registration manually or target a specific client:

```sh
python3 ~/.dotfiles/mcpproxy/register-clients.py
python3 ~/.dotfiles/mcpproxy/register-clients.py --client omp --force
```

Uninstalling the module removes `mcpproxy` from those client configs.

## Managing upstream servers

`~/.mcpproxy/mcp_config.json` is initialized as a regular, user-owned file (not a symlink) so personal, work, and ad-hoc servers can coexist without mutating tracked repository files. Default public servers declared in `mcpproxy/servers.json` (currently [Context7](https://context7.com/)) are upserted automatically on install.

Use `mcpproxy/upsert-server.py` to add, update, or remove servers idempotently:

```sh
# Upsert one or more server objects from a JSON file
python3 ~/.dotfiles/mcpproxy/upsert-server.py --file servers.json

# Remove a server by name
python3 ~/.dotfiles/mcpproxy/upsert-server.py --remove <name>
```

By default, upserted servers are automatically unquarantined and approved (`--no-approve` disables this).

Uninstalling the module leaves `~/.mcpproxy/mcp_config.json` untouched.

## Authentication

Check which upstream servers are connected or need sign-in:

```sh
mcpproxy upstream list
```

For any OAuth-protected server showing `Sign-in required`, sign in via the CLI or the Web UI (`http://127.0.0.1:41808/ui/`):

```sh
mcpproxy auth login --server=<name>
```

Tokens are persisted by `mcpproxy` across restarts.

## Tool approval

After a server connects and discovers tools (or when an upstream tool definition changes), `mcpproxy` may hold newly discovered or changed tools (`pending held`) until you review them.

Inspect held tools and approve them:

```sh
mcpproxy review show <name>
mcpproxy review approve <name> --all --yes
```
