# Install the dotfiles

Set up a Zsh-based shell and the tools you want on macOS, Ubuntu, WSL, or Codespaces.

| Goal                         | Start here                                                    |
| ---------------------------- | ------------------------------------------------------------- |
| Choose modules interactively | [Manage modules interactively](#manage-modules-interactively) |
| Install the standard set     | [Install the standard modules](#install-the-standard-modules) |
| Install specific modules     | [Install selected modules](#install-selected-modules)         |
| Remove a module              | [Uninstall a module](#uninstall-a-module)                     |

## Prerequisites

Install Git, curl, Bash, sudo, [Homebrew](https://brew.sh), and [mise](https://mise.jdx.dev/).

<!-- prettier-ignore-start -->

!!! warning "Linux prerequisites"
    Install the distribution's Zsh package. A `/etc/zprofile` is needed to load scripts in `/etc/profile.d/` globally.

<!-- prettier-ignore-end -->

## Manage modules interactively

After cloning the repository, install the manager before choosing modules:

```bash
bash ~/.dotfiles/dotfiles-manager/install.sh
~/.local/bin/dotfiles-manager
```

The installer installs Python and uv and downloads the manager's dependencies. Once `~/.local/bin` is on your `PATH`, run `dotfiles-manager` directly. Press F1 in the manager for help.

Review operation output for warnings, even when a command succeeds. The manager keeps private logs; scripts may print sensitive information, so review logs before sharing them.

Mise-managed tools can update automatically within their configured version requests. These updates do not run module upgrade scripts; see the [configuration reference](../reference/configuration.md).

## Install the standard modules

Clone the repository and set up the standard modules. Optional modules are excluded:

```bash
git clone https://github.com/fardjad/dotfiles.git ~/.dotfiles
~/.dotfiles/script/setup
```

## Install selected modules

After cloning the repository, install only the modules you want. For example, set up Node.js with:

```bash
~/.dotfiles/nodejs/install.sh
```

<!-- markdownlint-disable MD046 -->
<!-- prettier-ignore-start -->

!!! warning "Zsh configuration"
    The dotfiles are designed for Zsh. Install the Zsh module to use the shell configuration:

    ```bash
    ~/.dotfiles/zsh/install.sh
    ```

<!-- prettier-ignore-end -->

<!-- markdownlint-enable MD046 -->

Installers are designed to be rerun. See the [module catalog](../reference/modules.md) for module-specific caveats and the [configuration reference](../reference/configuration.md) for mise and symlink behavior.

## Uninstall a module

Run the module's uninstaller, replacing `nodejs` with the module directory you want to remove:

```bash
~/.dotfiles/nodejs/uninstall.sh
```

Review the module before uninstalling it. Other projects may use the same tools or versions, even if they were installed before the dotfiles.

| Item                        | What to expect                                                                                                                                                                       |
| --------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Declared tools and apps     | The uninstaller can remove declared tools and apps even if they were installed before the dotfiles. Shared dependency modules are not uninstalled automatically.                     |
| Mise tools                  | The module's managed configuration link must exist. Selected installed versions are removed; older versions can remain.                                                              |
| Homebrew packages           | A package declared by another enabled module is kept. Older formula versions can remain. Cask uninstallers may remove app data or system files and request administrator privileges. |
| Configuration and user data | Managed links are removed. `.backup` files and user data are kept; restore a backup manually if needed.                                                                              |
| Shell integration           | Disabled for new Zsh sessions. Restart the terminal to apply the change, or rerun `install.sh` to enable it again.                                                                   |
| System preferences          | Not undone. The [Zsh uninstaller](../reference/modules/zsh.md) switches a Homebrew Zsh login shell to a system shell before removal.                                                 |

Uninstallers can be run more than once. Read their output for items left for manual review, such as [Jcode](../reference/modules/jcode.md) builds and [Herdr](../reference/modules/herdr.md) plugins.

!!! note "Why might a tool remain installed?"
The uninstaller leaves mise tools alone if the module's configuration link is missing or user-managed. It also keeps packages used by another enabled module. These checks protect installations whose ownership is unclear.

## User actions

Use the actions that apply to the modules and features you want.

### After setup

- Check the setup output for errors and restart your terminal. If setup reports a Homebrew problem, run `brew doctor` and review its advice.
- For [LazyVim](../reference/modules/lazyvim.md), make Python available before starting Neovim. A Nerd Font and the `gdu` disk-usage tool are optional.
- For [MCPProxy](../reference/modules/mcpproxy.md), restart any running AI coding harnesses once so they pick up their per-client `readonly` credentials. Use `mcp-mode full` / `mcp-mode readonly` to switch access live without reconnecting.

### When needed

- Start an accessible Docker engine before installing the [Docker module](../reference/modules/docker.md).
- Install [Ghostty](../reference/modules/ghostty.md) and its font if they are not already available.
- Review the [Herdr plugin requirements](../reference/modules/herdr.md) before setup, including the plugin sources and the required build and clipboard tools.
- If setup reports a configuration conflict, review the [configuration reference](../reference/configuration.md). For source or asset conflicts, see the [Jcode](../reference/modules/jcode.md) or [Herdr](../reference/modules/herdr.md) guidance.
- To upgrade Node.js or review unused versions, follow the [Node.js guidance](../reference/modules/nodejs.md).
- On macOS, optional steps include [automatic updates](../reference/modules/macos.md), [Brave policies](configure-brave.md), and the [Bitwarden SSH agent](configure-bitwarden-ssh.md).

## OS-specific notes

For macOS-specific steps, see [Apply macOS defaults](configure-macos.md) and [Install Rosetta](install-rosetta.md).
