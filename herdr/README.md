# Herdr plugins and shortcuts

The dotfiles configure three plugins for [Herdr](https://github.com/herdrdev/herdr):

| Plugin                                                     | Use it to                                                                                    |
| ---------------------------------------------------------- | -------------------------------------------------------------------------------------------- |
| [Annotate](https://github.com/plannotator/herdr-annotate)  | Comment on terminal text, review documents and agent replies, and send feedback to an agent. |
| [Sidebar](https://github.com/alexarthurs/herdr-sidebar)    | Browse files and work with Git in a sidebar.                                                 |
| [Navigator](https://github.com/thanhdat77/herdr-navigator) | Search for and open workspaces, agents, projects, and other destinations.                    |

## Shortcuts

These shortcuts use Herdr's default prefix, `Ctrl+B`. Press `Ctrl+B`, release it, then press the key shown after `prefix`. For example, `prefix+a` means `Ctrl+B`, then `a`.

### Annotate text

Select text in a terminal pane, then press `prefix+a` to write a comment. Press `Ctrl+S` in the comment editor to save it.

| Shortcut         | Action                                                                                |
| ---------------- | ------------------------------------------------------------------------------------- |
| `prefix+a`       | Comment on selected text.                                                             |
| `prefix+Shift+a` | Copy all annotations as Markdown.                                                     |
| `prefix+Ctrl+a`  | Copy all annotations as Markdown and archive them.                                    |
| `prefix+Ctrl+v`  | Paste annotations into the focused agent's prompt without sending, then archive them. |
| `prefix+Ctrl+s`  | Send annotations to the focused agent and archive them.                               |
| `prefix+m`       | Open the annotation manager to review, edit, or restore annotations.                  |

Pasting or sending requires a recognized agent in the focused pane that is ready for input. On Linux, clipboard actions require `wl-copy`, `xclip`, or `xsel`.

### Review documents and replies

| Shortcut        | Action                                            |
| --------------- | ------------------------------------------------- |
| `prefix+Ctrl+d` | Review Markdown documents in the current folder.  |
| `prefix+Alt+o`  | Choose from the agent's recent replies to review. |
| `prefix+Ctrl+o` | Review the agent's newest reply without a picker. |

### Navigate and browse

| Shortcut   | Action                                                           |
| ---------- | ---------------------------------------------------------------- |
| `prefix+f` | Open or close the file Sidebar.                                  |
| `prefix+t` | Open Navigator; type to search and press Enter to open a result. |

Herdr's built-in sidebar still uses `prefix+b`. Configure the file Sidebar's position and other settings in its own UI.

## Install and troubleshoot

Run `bash herdr/install.sh` from the dotfiles repository to install Herdr and the declared plugins. Plugin installation runs upstream build hooks without prompting; review and trust the sources first. Do not run another plugin manager at the same time.

Healthy plugins are left as installed, not updated. Missing or unhealthy plugins are reinstalled, and disabled plugins stay disabled. Setup stops if a plugin belongs to a different source or the plugin registry is inconsistent. Resolve the conflict before retrying. The module installer provides Cargo for Navigator and Sidebar builds.

To run only the plugin installer, use `HERDR_BIN=/path/to/herdr python3 herdr/install-plugins.py` with Python 3.11 or newer and Cargo on `PATH`. Add plugin declarations to `herdr/plugins.toml` as `[[plugin]]` entries with an `id` and GitHub `source`.

## Change shortcuts

Edit `herdr/herdr.symlink/config.toml` to change the bindings. Check the configuration and apply it to a running server:

```sh
herdr config check
herdr server reload-config
```

Run `herdr --default-config` to inspect Herdr's built-in bindings.
