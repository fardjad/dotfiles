# tmux

[tmux](https://github.com/tmux/tmux) is a terminal multiplexer for managing sessions, windows, and panes. [TPM](https://github.com/tmux-plugins/tpm) manages tmux plugins.

This module provides tmux with the repository configuration and TPM. It links `~/.tmux.conf` and `~/.tmux`, and clones TPM if absent. Start tmux and press `prefix+I` to install the configured plugins.

On non-macOS systems the installer warns when `xclip` or `wl-copy` is missing. For clipboard integration, make xclip available for an X11 session, or wl-clipboard (providing `wl-copy` and `wl-paste`) for a Wayland session. The configuration adds a paste binding when `XDG_SESSION_TYPE=x11` and xclip is available, or when `XDG_SESSION_TYPE=wayland` and wl-paste is available.

The Wayland setup checks for `wl-copy`, but its attempt to set tmux's `copy-command` does not take effect. To set it for the current tmux server, run `tmux set-option -s copy-command 'wl-copy -p'`.
