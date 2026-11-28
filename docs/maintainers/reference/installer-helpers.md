# Installer helper reference

[`script/bootstrap.bash`](https://github.com/fardjad/dotfiles/blob/master/script/bootstrap.bash) provides these shell helpers. For working examples, see [Use installer helpers](../how-to/use-installer-helpers.md).

## Bootstrap environment

The bootstrap captures the current working directory when sourced.

| Export | Value |
| --- | --- |
| `DOTFILES` | Absolute repository path. |
| `MODULE_DIR` | Current directory when bootstrap is sourced; the base for relative `link_file` sources. |

Bootstrap also exports `NONINTERACTIVE=1` and `HOMEBREW_BUNDLE_NO_LOCK=1`.

## Checks and messages

| Signature | Behavior |
| --- | --- |
| `check_command name` | Returns success if `command -v` resolves the name; otherwise returns failure. Does not install or check versions. |
| `info message` | Prints an informational status message. |
| `user message` | Prints a message for the user. |
| `success message` | Prints a success message. |
| `fail message` | Prints a failure message and exits the shell with status 255. |
| `is_mac` | Returns success when `OSTYPE` starts with `darwin`. |
| `is_codespaces` | Returns success when `CODESPACES` is nonempty. |

Messages are `printf` format strings; untrusted text or unescaped `%` characters can alter output. With `set -u`, an unset `CODESPACES` causes `is_codespaces` to fail before it can return a status.

## module_enable

`module_enable` removes the current module's disabled marker under `$XDG_STATE_HOME/dotfiles/disabled-modules/`. An empty or relative `XDG_STATE_HOME` uses `$HOME/.local/state` instead. Installers call it to re-enable shell integration after an uninstall.

## Uninstall helpers

Source `script/bootstrap.bash` in a module's uninstaller. Each module selects and orders the operations it needs.

| Helper | Behavior |
| --- | --- |
| `module_disable` | Disables shell integration and initializes retry state for the current module. |
| `unlink_managed source destination` | Removes the destination only if it is a symlink to the specified module source; preserves unmanaged files and backups. |
| `uninstall_mise` | Removes the module's selected installed mise versions and managed config link when ownership can be established. |
| `uninstall_brew` | Removes packages declared in the module's Brewfile, subject to dependency and login-shell safety checks. |

Package removals record progress so a retry does not remove another version of an already processed tool. Cask uninstallers can modify application data or system integration.

## brew_bundle_install

| Item | Contract |
| --- | --- |
| Signature | `brew_bundle_install [args...]` |
| Input | Homebrew and a `Brewfile` in the current directory by default. |
| Action | Runs `brew bundle install -q` with the supplied arguments and filters its output. |
| Failure | Calls `fail` if Homebrew is unavailable. The helper does not enable `pipefail`, so the output pipeline can mask an upstream failure. |

## mise_install_module

| Item | Contract |
| --- | --- |
| Signature | `mise_install_module` |
| Input | mise and a `mise.toml` in the current directory. |
| Config link | `MISE_CONFIG_DIR/conf.d/<module>.toml`; defaults to `${XDG_CONFIG_HOME:-$HOME/.config}/mise/conf.d/<module>.toml`. |
| Tool selection | Extracts names from assignments directly under `[tools]` and `[tool_alias]`, then runs `mise --yes install`. Subtable-only declarations are not selected. |
| Existing destination | Reuses a matching link. An unmanaged file or link is preserved; the helper returns successfully without installing. |

The parser is line-oriented rather than a general TOML parser. See the [Kubernetes configuration](https://github.com/fardjad/dotfiles/blob/master/k8s/mise.toml) for alias-backed tools.

## link_file

`link_file source destination` resolves a relative source from `MODULE_DIR`, then resolves it with `readlink -f`. The destination's parent must already exist.

| Destination | Behavior |
| --- | --- |
| Matching symlink | Skipped when `readlink` matches the resolved source. |
| Other existing destination | Moved to `<destination>.backup` before linking. |
| Missing or dangling symlink | Linked without a backup; the existence check uses `-e`. |

The helper does not rotate backups. An existing backup is subject to `mv` behavior; a dangling destination symlink is not preserved.

## remote_bash_install

| Item | Contract |
| --- | --- |
| Signature | `remote_bash_install URL [args...]` |
| Input | A script URL and curl; additional arguments are forwarded to the script. |
| Action | Pipes the download to Bash with `CI=true` and `SHELL=/bin/false`. These settings discourage profile changes but do not make untrusted scripts safe. |
| Failure | Missing URL returns failure; missing curl calls `fail`. The helper does not enable `pipefail`, so a failed download can be masked. With `set -e`, a failing pipeline can exit before the final error message. |
