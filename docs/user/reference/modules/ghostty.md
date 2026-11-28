# ghostty

[Ghostty](https://ghostty.org/) is a terminal emulator.

This module links the Ghostty configuration with JetBrains Mono Nerd Font Mono Regular at size 14. On macOS it uses `~/Library/Application Support/com.mitchellh.ghostty/config.ghostty`; elsewhere it uses `${XDG_CONFIG_HOME:-~/.config}/ghostty/config.ghostty`. An existing config is backed up before linking; reruns leave the link unchanged.

The module configures Ghostty but does not install it or the font. On macOS, the `macos` module installs both.
