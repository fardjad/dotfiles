# Zsh

[Zsh](https://www.zsh.org/) is a command-line shell with interactive features and scripting support. [Antidote](https://github.com/mattmc3/antidote) manages Zsh plugins.

This module provides Zsh and Antidote, installs [eza](eza.md) and its shared Rust dependency, and sets up the Zsh configuration. It makes Homebrew Zsh the user's login shell when needed and adds it to `/etc/shells`.

When Homebrew Zsh is the current login shell, uninstalling changes it to `/bin/zsh` or, if unavailable, `/bin/bash`. The system shell must be executable and listed in `/etc/shells`. Changing it may require authentication. If the shell cannot be changed or verified, the uninstaller stops before removing Zsh; resolve the error and retry. Other login shells are left unchanged.

The configuration loads top-level module `*.zsh` files, excluding `node_modules`, `script`, paths containing `.disable`, and modules disabled by their uninstallers. This includes configuration-only modules.

Zsh uses mise shims instead of adding every active tool directory to `PATH`. Shims select the tool version for the current directory, but mise environment variables and directory-change hooks are not applied to the shell. Use `mise exec -- <command>` when a command needs the full mise environment. Run `mise reshim` after installing global executables outside mise, and restart existing terminal sessions to remove old activation hooks.

Zsh removes duplicate `PATH` entries, keeping the first occurrence, including entries inherited from the parent shell.
