# mcpproxy

[MCPProxy](https://mcpproxy.app) is a local proxy that federates multiple Model Context Protocol (MCP) servers behind a single HTTP endpoint (`http://127.0.0.1:41808/mcp/`), with an embedded web UI at `http://127.0.0.1:41808/ui/`.

## Background service

Installing this module starts `mcpproxy serve` automatically at login:

- **macOS:** user LaunchAgent at `~/Library/LaunchAgents/com.mcpproxy.serve.plist`, with logs in `~/.mcpproxy/launchd.stdout.log` and `~/.mcpproxy/launchd.stderr.log`.
- **Linux:** user systemd unit at `~/.config/systemd/user/mcpproxy.service` (when `systemctl --user` is available).

Anonymous telemetry is disabled by default across the background service (`MCPPROXY_TELEMETRY=false`), new `~/.mcpproxy/mcp_config.json` files (`telemetry.enabled: false`), and interactive shells (`mcpproxy/init.zsh`).

Uninstalling the module stops and removes the service.

## Profiles and access modes

Two profiles are declared in `mcpproxy/profiles.json` and synced automatically on install and whenever upstream servers are added or removed:

| Profile | Access | Details |
| --- | --- | --- |
| `readonly` | Read-only | All configured servers, capped at `read` tier, `code_execution` disabled |
| `full` | Unrestricted | All configured servers, no tier cap |

Unauthenticated callers are also confined to `readonly` (`anonymous_profile`).

To sync profiles manually after editing `mcpproxy/profiles.json`:

```sh
python3 ~/.dotfiles/mcpproxy/sync-profiles.py
```

### Switching modes without reconnecting

Each registered harness gets its own MCPProxy client credential bound to `readonly` by default. Use the `mcp-mode` shell command (from `mcpproxy/init.zsh`) to switch one or all harnesses between `readonly` and `full` live—changes take effect on the next tool call without editing client configs or reconnecting:

| Command | Effect |
| --- | --- |
| `mcp-mode status` | Show all clients and their active profile bindings |
| `mcp-mode full` | Switch all bound clients to `full` |
| `mcp-mode readonly` | Switch all bound clients back to `readonly` |
| `mcp-mode full <client-id>` | Switch one client (e.g. `omp`, `claude-code`, `claude-desktop`, `opencode`) |
| `mcp-mode reset [harness]` | Revoke credentials, remove config entries, and reconnect cleanly (defaults to all) |
| `mcp-mode clear-sessions` | Clear session/activity history and stale `other` client rows from `~/.mcpproxy/config.db` (preserves OAuth tokens, tool approvals, profiles, and active credentials) |

You can also switch client profiles from the Web UI (`http://127.0.0.1:41808/ui/` → **Clients**).

## Client registration

The installer registers `mcpproxy` (`http://127.0.0.1:41808/mcp/`) in each detected AI coding harness with a locked per-client credential bound to `readonly`:

| Harness | Client ID | Config file |
| --- | --- | --- |
| **Claude Code** (also inherited by **jcode**) | `claude-code` | `~/.claude.json` |
| **Claude Desktop** (via `mcp-remote`) | `claude-desktop` | `~/Library/Application Support/Claude/claude_desktop_config.json` |
| **OpenCode** | `opencode` | `~/.config/opencode/opencode.jsonc` |
| **omp** | `omp` | `~/.omp/agent/mcp.json` |

To register, reset, or remove harnesses manually:

```sh
# Register all detected harnesses (preserves existing credentials)
python3 ~/.dotfiles/mcpproxy/register-clients.py

# Target a specific harness or initial profile
python3 ~/.dotfiles/mcpproxy/register-clients.py --client omp --force
python3 ~/.dotfiles/mcpproxy/register-clients.py --client claude --profile full

# Revoke credentials and reconnect cleanly
python3 ~/.dotfiles/mcpproxy/register-clients.py --reset

# Remove entries and revoke credentials
python3 ~/.dotfiles/mcpproxy/register-clients.py --remove
```

Restart an active harness once after initial registration or `--reset` so it picks up the new `X-API-Key` header. Uninstalling the module removes `mcpproxy` from those client configs and revokes their credentials.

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

### Recovering expired AWS SSO sessions

Some upstream servers authenticate through the [AWS CLI](https://aws.amazon.com/cli/) SSO cache instead of mcpproxy's OAuth flow. When that SSO session expires, `mcpproxy upstream list` reports `Error` for the server rather than `Sign-in required`, and `mcpproxy auth login` does not fix it.

Check the server logs for the cause:

```sh
mcpproxy upstream logs <name>
```

Messages such as `Token has expired and refresh failed` or `InvalidGrantException` mean the AWS session needs a fresh sign-in. Refresh it, then restart the server so it picks up the new credentials:

```sh
aws sso login --sso-session <session>
mcpproxy upstream restart <name>
```

Run `mcpproxy upstream list` again to confirm the server is connected.

## Tool approval

After a server connects and discovers tools (or when an upstream tool definition changes), `mcpproxy` may hold newly discovered or changed tools (`pending held`) until you review them.

Inspect held tools and approve them:

```sh
mcpproxy review show <name>
mcpproxy review approve <name> --all --yes
```
