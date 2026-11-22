# Configure the Bitwarden SSH agent socket

On macOS, run the optional script separately from the personal bundle installer:

```bash
~/.dotfiles/macos-personal.optional/bitwarden/configure-ssh-auth-sock.sh
```

The script writes `~/Library/LaunchAgents/com.bitwarden.SSH_AUTH_SOCK.plist`, replacing an existing file, and enables and bootstraps the LaunchAgent. If the agent is already running, it is booted out first. The agent links the Bitwarden SSH agent socket to `SSH_AUTH_SOCK`. See the [script](https://github.com/fardjad/dotfiles/blob/master/macos-personal.optional/bitwarden/configure-ssh-auth-sock.sh).
