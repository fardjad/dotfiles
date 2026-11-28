# Zsh

[Zsh](https://www.zsh.org/) is a command-line shell with interactive features and scripting support. [Antidote](https://github.com/mattmc3/antidote) manages Zsh plugins.

This module provides Zsh and Antidote, sets up the Zsh configuration, and makes Homebrew Zsh the user's login shell when needed. It adds Homebrew Zsh to `/etc/shells`.

For `ls` to work with this configuration, install [eza](eza.md) or GNU ls and make it available on `PATH`. To install the eza module, run `~/.dotfiles/eza/install.sh`.

The configuration loads top-level module `*.zsh` files, excluding `node_modules`, `script`, paths containing `.disable`, and modules disabled by their uninstallers. This includes configuration-only modules.

Zsh uses mise shims instead of adding every active tool directory to `PATH`. Shims select the tool version for the current directory, but mise environment variables and directory-change hooks are not applied to the shell. Use `mise exec -- <command>` when a command needs the full mise environment. Run `mise reshim` after installing global executables outside mise, and restart existing terminal sessions to remove old activation hooks.

Zsh removes duplicate `PATH` entries, keeping the first occurrence, including entries inherited from the parent shell.
