# Manage encrypted work secrets

Store work-specific configuration such as `~/.aws/config` and internal MCP server definitions in this public repository by encrypting them with [age](https://github.com/FiloSottile/age).

Tracked secrets are declared in `macos-work.optional/secrets/manifest.toml`. Only the manifest, the public recipient key (`macos-work.optional/secrets/recipient.txt`), and encrypted `.age` files are committed. The private key stays outside the repository at `~/.config/age/keys.txt`.

## Prerequisites

- The `age` module is installed.
- You have a password manager (such as Bitwarden) to back up your private key.

## One-time setup

1. Generate an `age` key pair outside the repository:

   ```sh
   mkdir -p ~/.config/age
   chmod 700 ~/.config/age
   age-keygen -o ~/.config/age/keys.txt
   chmod 600 ~/.config/age/keys.txt
   ```

2. Back up `~/.config/age/keys.txt` in your password manager. Do not commit it.

3. Save the public key (`age1...`) into `macos-work.optional/secrets/recipient.txt`:

   ```sh
   age-keygen -y ~/.config/age/keys.txt > macos-work.optional/secrets/recipient.txt
   ```

## Import, apply, and diff

Use the `just` recipes (or `python3 macos-work.optional/sync-secrets.py` directly):

- **Check drift without modifying files:**

  ```sh
  just work-secrets-diff
  ```

- **Import local files into `macos-work.optional/secrets/*.age` (encrypts changed files):**

  ```sh
  just work-secrets-import
  ```

  Files whose plaintext has not changed are skipped so Git diffs stay clean. Commit `recipient.txt`, `manifest.toml`, and the `.age` files; `*.local.json` is ignored by Git.

- **Apply repository files to your machine (decrypts and runs hooks):**

  ```sh
  just work-secrets-apply
  ```

  This writes each manifest entry to its `local` path with the configured permissions and runs any `post_decrypt` hook (for example, upserting work MCP servers into `~/.mcpproxy/mcp_config.json` and syncing the `readonly` and `full` MCPProxy profiles).

## Add another encrypted file

Append a `[[files]]` entry to `macos-work.optional/secrets/manifest.toml`:

```toml
[[files]]
name = "example"
encrypted = "example.age"
local = "~/.config/example/config.toml"
mode = "0600"
dir_mode = "0700"
```

Optional fields:
- `mode` / `dir_mode`: octal permissions applied on decrypt.
- `post_decrypt`: command array executed after decrypting (`{local}` expands to the decrypted path).

Then run `just work-secrets-import` and commit `manifest.toml` and `example.age`.

## Restore on a new machine

1. Restore your private key from your password manager to `~/.config/age/keys.txt` (`chmod 600`).
2. Run `./macos-work.optional/install.sh` (or `just work-secrets-apply`).
3. Sign in to any OAuth-protected MCP servers that show `Sign-in required`:

   ```sh
   mcpproxy upstream list
   mcpproxy auth login --server=<name>
   ```

   MCP servers that authenticate through AWS SSO appear as `Error` instead. Run `aws sso login --sso-session <session>` and restart the server. See [Recovering expired AWS SSO sessions](../reference/modules/macos-work.optional.md#recovering-expired-aws-sso-sessions) for details.

When run via `install.sh`, missing `age` or `~/.config/age/keys.txt` skips decryption without failing. Set `AGE_KEY_FILE=/path/to/keys.txt` to use a different key path.
