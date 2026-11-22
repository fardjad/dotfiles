# tmux

The installer installs tmux with Homebrew, links `~/.tmux.conf` and `~/.tmux`, and clones TPM if absent. Start tmux and press `prefix+I` to install the configured plugins.

On non-macOS systems the installer warns when `xclip` or `wl-copy` is missing. The clipboard configuration selects X11 support when `XDG_SESSION_TYPE=x11` and xclip is available, or Wayland support when `XDG_SESSION_TYPE=wayland` and both `wl-copy` and `wl-paste` are available.
