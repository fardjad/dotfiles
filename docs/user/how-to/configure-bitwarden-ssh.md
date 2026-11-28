# Configure the Bitwarden SSH agent socket

On macOS, use Bitwarden's SSH agent with SSH clients that rely on `SSH_AUTH_SOCK`. Enable the SSH agent in Bitwarden, then run:

```bash
~/.dotfiles/macos-personal.optional/bitwarden/configure-ssh-auth-sock.sh
```

This installs and loads a LaunchAgent in the current user's graphical session. The agent links the `SSH_AUTH_SOCK` path to `~/.bitwarden-ssh-agent.sock`. It replaces any existing `~/Library/LaunchAgents/com.bitwarden.SSH_AUTH_SOCK.plist` without a backup and may replace an existing file at the `SSH_AUTH_SOCK` path. Back up anything you need before running it.
An existing agent with the same label is unloaded before the new one is loaded; if loading fails, it may remain unloaded. See the [script](https://github.com/fardjad/dotfiles/blob/master/macos-personal.optional/bitwarden/configure-ssh-auth-sock.sh).
