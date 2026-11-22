# pkg-config

This configuration-only module has no installer. Its Zsh file selects `/usr/bin/pkg-config` and exposes the system and Homebrew `.pc` paths when Homebrew, system pkg-config, and Homebrew's pkg-config executable are present. When those conditions hold, it replaces `PKG_CONFIG` and `PKG_CONFIG_PATH` in that shell.
