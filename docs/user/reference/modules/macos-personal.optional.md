# macos-personal.optional

This optional module contains apps the author uses on personal Macs, including software that requires a license. They may not be suitable for every machine. The module is excluded from bulk setup and skips non-macOS systems when run directly. To install its apps, run:

```sh
bash ~/.dotfiles/macos-personal.optional/install.sh
```

The module installs:

- [Bitwarden](https://bitwarden.com/), a password manager.
- [Brave](https://brave.com/), a web browser.
- [JDownloader](https://jdownloader.org/), a download manager.
- [Jellyfin Media Player](https://jellyfin.org/), a client for Jellyfin media servers.
- [Syncthing](https://github.com/syncthing/syncthing-macos), a macOS app for peer-to-peer file synchronization.
- [Tailscale](https://tailscale.com/), a private networking app.
- [Tor Browser](https://www.torproject.org/), a browser that routes traffic through the Tor network.
- [Affinity Designer](https://affinity.serif.com/designer/), a vector graphics editor.
- [Affinity Photo](https://affinity.serif.com/photo/), a photo editor.
- [Affinity Publisher](https://affinity.serif.com/publisher/), a page layout and publishing app.
- [DaisyDisk](https://daisydiskapp.com/), a disk space analyzer.
- [iStat Menus](https://bjango.com/mac/istatmenus/), a system monitor for the menu bar.
- [LaunchControl](https://www.soma-zone.com/LaunchControl/), a graphical manager for launchd jobs.
- [Mountain Duck](https://mountainduck.io/), an app for mounting remote storage as local volumes.

The module does not automatically configure Brave policies or the Bitwarden SSH agent. See [Configure Brave policies](../../how-to/configure-brave.md) and [Configure the Bitwarden SSH agent socket](../../how-to/configure-bitwarden-ssh.md).
