# LazyVim

The installer installs Neovim through mise and links the LazyVim configuration only if `~/.config/nvim` does not already exist, including as a symlink. It warns if neither `python` nor `python3` is available and recommends a Nerd Font. gdu is optional for the disk-usage terminal. Zsh sets `EDITOR=nvim`, except in JetBrains terminals where it uses `vim`.

The separate `lazyvim/nuke-nvim-config.sh` deletes the Neovim config, data, state, and cache directories under the home directory. It is not part of bulk setup; do not run it unless you intend to delete those files. See the [customization specification](../lazyvim-customizations.md) and [cheatsheet](../lazyvim-cheatsheet.md).
