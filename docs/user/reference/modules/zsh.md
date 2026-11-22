# Zsh

The installer installs Zsh and Antidote through Homebrew, adds Homebrew Zsh to `/etc/shells`, changes the user's login shell to it when needed, and links the shell configuration. On non-macOS systems the shell change uses sudo. The installer recommends eza or GNU ls for `ls`.

The configuration loads top-level module `*.zsh` files, excluding `node_modules`, `script`, and paths containing `.disable`. This includes configuration-only modules.

Zsh uses mise shims instead of adding every active tool directory to `PATH`. Shims select the tool version for the current directory, but mise environment variables and directory-change hooks are not applied to the shell. Use `mise exec -- <command>` when a command needs the full mise environment. Run `mise reshim` after installing global executables outside mise, and restart existing terminal sessions to remove old activation hooks.

Zsh removes duplicate `PATH` entries, keeping the first occurrence, including entries inherited from the parent shell.
