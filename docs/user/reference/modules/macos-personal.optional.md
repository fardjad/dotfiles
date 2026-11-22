# macos-personal.optional

This module is excluded from bulk setup and skips non-macOS systems when run directly. To install its Homebrew bundle, run:

```sh
bash ~/.dotfiles/macos-personal.optional/install.sh
```

The bundle installs Bitwarden, Brave, JDownloader, Jellyfin Media Player, Syncthing, Tailscale, Tor Browser, Affinity Designer, Affinity Photo, Affinity Publisher, DaisyDisk, iStat Menus, LaunchControl, and Mountain Duck.

The bundle does not automatically configure Brave policies or the Bitwarden SSH agent. See [Configure Brave policies](../../how-to/configure-brave.md) and [Configure the Bitwarden SSH agent socket](../../how-to/configure-bitwarden-ssh.md).
