# LazyVim

[Neovim](https://neovim.io/) is a text editor; [LazyVim](https://www.lazyvim.org/) is a Neovim configuration built around plugins. This module provides Neovim and a LazyVim configuration. It also installs [Tree-sitter CLI](https://tree-sitter.github.io/tree-sitter/) for parser generation and builds. An existing `~/.config/nvim`, including a symlink, is left unchanged. To use the repository configuration instead, first move or remove the existing configuration, then rerun the installer.

Make sure `python` or `python3` is available before running Neovim. A [Nerd Font](https://www.nerdfonts.com/font-downloads) is recommended, and [gdu](https://github.com/dundee/gdu), a disk-usage analyzer, is optional for the disk-usage terminal. Zsh sets `EDITOR=nvim`, except in JetBrains terminals where it uses `vim`.

The separate `lazyvim/nuke-nvim-config.sh` deletes the Neovim config, data, state, and cache directories under the home directory. It is not part of bulk setup; do not run it unless you intend to delete those files. See [LazyVim customizations and shortcuts](../lazyvim-customizations.md).
