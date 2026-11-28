# LazyVim customizations and shortcuts

This page describes the intended behavior of the repository's LazyVim configuration and its useful shortcuts.

## Editor behavior

- The leader and local leader keys are both `,`.
- Lines do not wrap, including in prose files. Vertical guides mark columns 80 and 120.
- Markdown is shown without concealment, so its source and table alignment remain visible.
- The colorscheme is Base16 Eighties.
- Unmodified buffers reload when their files change outside Neovim. Neovim checks when focus returns, when entering a buffer, and when the cursor is idle.

## Shortcuts and commands

The tables include repository customizations and useful LazyVim defaults. For leader shortcuts, press `,` followed by the keys shown.

### Explorer

| Shortcut                 | Action                                                              |
| ------------------------ | ------------------------------------------------------------------- |
| `Ctrl-/` or `,fE`        | Toggle the Snacks explorer rooted at the current working directory. |
| `,e`                     | Toggle the explorer rooted at the project root.                     |
| `.` in the explorer      | Set the root to the selected directory or file's directory.         |
| `Ctrl-t` in the explorer | Open a terminal rooted at the selected item's directory.            |

### Panes

| Shortcut                    | Action                                        |
| --------------------------- | --------------------------------------------- |
| `Ctrl-Alt-h` / `Ctrl-Alt-l` | Narrow / widen the current pane one step.     |
| `Ctrl-Alt-j` / `Ctrl-Alt-k` | Shorten / heighten the current pane one step. |
| `Ctrl-w H` / `Ctrl-w L`     | Move the current pane to the left / right.    |
| `Ctrl-w J` / `Ctrl-w K`     | Move the current pane to the bottom / top.    |

Resizing works in normal and terminal modes. To move a pane from terminal input mode, press `Ctrl-\` then `Ctrl-n` first.

### Git

Press `,gg` to open lazygit at the repository root. Select a file and press `Space` to stage or unstage it, or `Enter` to inspect its diff.

### Terminals

| Shortcut                        | Action                                                                                                                                                                                               |
| ------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `,t`                            | Open a new terminal in the current window. When it exits, restore the previous buffer without closing the pane.                                                                                      |
| `,T`                            | Choose a Snacks terminal buffer, including a hidden one.                                                                                                                                             |
| `Ctrl-Backtick`                 | Toggle a Snacks terminal. Prefix it with a number to use an independent terminal; for example, `2` then `Ctrl-Backtick` selects terminal 2. Repeat the numbered shortcut to return to that terminal. |
| `Ctrl-/` in terminal input mode | Hide the terminal.                                                                                                                                                                                   |

In the `,T` picker, press `Enter` to open the selected terminal in the current window, `Ctrl-s` for a horizontal split, `Ctrl-v` for a vertical split, or `Ctrl-t` for a new tab.

To close a terminal window or split without ending its process, use `Ctrl-w c` or `:close`. To replace a terminal in one window while it remains open elsewhere, focus that window, open `,,`, and select another buffer with `Enter`. Do not use `Ctrl-x` or `dd` in `,,`: they delete the selected buffer and may stop its terminal process.

### Buffers

| Shortcut          | Action                                         |
| ----------------- | ---------------------------------------------- |
| `Shift-h` or `[b` | Go to the previous buffer.                     |
| `Shift-l` or `]b` | Go to the next buffer.                         |
| `,,` or `,fb`     | Search and switch to an open buffer.           |
| `,bj`             | Pick a visible buffer by its displayed letter. |

### Reload configuration

Run `:ReloadConfig` to reload user options, autocmds, and keymaps without restarting Neovim. Plugin-spec changes require a restart.

## Format a document

Run `:FormatDocument` to format the current buffer without saving it. The formatter depends on the filetype:

| Filetype                    | Formatter | Line ranges                                                                     |
| --------------------------- | --------- | ------------------------------------------------------------------------------- |
| Markdown, JSON, JSONC, YAML | Prettier  | Supported for fragments valid on their own. Markdown wraps prose at 80 columns. |
| Shell                       | shfmt     | Whole buffer only.                                                              |
| Dockerfile                  | dockerfmt | Whole buffer only.                                                              |
| TOML                        | Taplo     | Whole buffer only.                                                              |

For example, `:10,20FormatDocument` formats lines 10 through 20 when the filetype supports ranges. Prettier requires Bun or Node.js and reports when the buffer is already formatted. If shfmt is missing, the plugin installs it through Go; if Taplo is missing, it installs `taplo-cli` through Cargo when Rust is available.

## Configuration sources

- [Options](https://github.com/fardjad/dotfiles/blob/master/lazyvim/config.symlink/lua/config/options.lua), [autocmds](https://github.com/fardjad/dotfiles/blob/master/lazyvim/config.symlink/lua/config/autocmds.lua), and [keymaps](https://github.com/fardjad/dotfiles/blob/master/lazyvim/config.symlink/lua/config/keymaps.lua) define the editor settings and shortcuts.
- The terminal picker is implemented in [terminal_picker.lua](https://github.com/fardjad/dotfiles/blob/master/lazyvim/config.symlink/lua/config/terminal_picker.lua), separate from the keymaps.
- The local formatter's [plugin specification](https://github.com/fardjad/dotfiles/blob/master/lazyvim/config.symlink/lua/plugins/document_format.lua) loads its [implementation](https://github.com/fardjad/dotfiles/tree/master/lazyvim/config.symlink/lua/document_format/).
- The [colorscheme configuration](https://github.com/fardjad/dotfiles/blob/master/lazyvim/config.symlink/lua/plugins/base16.lua) selects Base16 Eighties; the [lazygit module](https://github.com/fardjad/dotfiles/tree/master/lazygit/) provides lazygit.
