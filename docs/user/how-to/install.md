# Install the dotfiles

These dotfiles support macOS, Ubuntu, WSL, and Codespaces. The shell configuration uses Zsh.

## Prerequisites

Install Git, curl, Bash, sudo, [Homebrew](https://brew.sh), and [mise](https://mise.jdx.dev/).

!!! warning "Linux prerequisites"
    Install the distribution's Zsh package. A `/etc/zprofile` is needed to load scripts in `/etc/profile.d/` globally.

## Manage modules interactively

After cloning the repository, install the manager before choosing modules:

```bash
bash ~/.dotfiles/dotfiles-manager/install.sh
~/.local/bin/dotfiles-manager
```

The installer also installs Python and uv and downloads the manager's dependencies. Bulk setup installs the manager before the other modules. Once `~/.local/bin` is on your `PATH`, run `dotfiles-manager` directly. If its Python interpreter is removed after an update, the manager rebuilds its private environment on the next start; this may download dependencies. Older environments remain until the manager is uninstalled.

Select a module to install, upgrade, uninstall, enable, or disable it. The install button changes to **Upgrade** when the manager has a record of a successful installation, including one run outside the manager. Upgrade uses the module's upgrade procedure when available; otherwise it reruns installation, which may not upgrade every tool. For an unrecorded module, the button runs installation.

The tools managed by mise can update automatically within their configured version requests; see the [configuration reference](../reference/configuration.md). These updates do not run module upgrade scripts.

View a module's documentation by highlighting it when no modules are selected, or by selecting it alone. Press Space or Enter to select modules, or use **Select visible** and **Clear selection**. A batch runs selected modules one at a time and stops at the first failure; review the results for modules that did not run. With no selection, an action applies to the highlighted module.

Use `j` and `k` to navigate lists or scroll content, `g` and `G` to jump to the beginning or end, and `h` and `l` to focus the list or details pane. Press `/` to search and Escape to leave the filter. Press `?` outside a text field, or F1 anywhere in the main interface, for all keyboard shortcuts. Module action shortcuts open the same confirmation as their buttons.

The record shows that an installer completed, not that every tool is still present. Installations from before tracking began are unrecorded. Review the operation output for warnings and follow-up actions, even when the command succeeds. Commands can request terminal input or administrator approval.

The shell integration button enables or disables the selected modules for new Zsh sessions. For mixed selections, it toggles each module's current state; modules without shell integration are skipped. This does not change installed packages or installation records. Restart the terminal to apply the change. A module installer enables its shell integration again.

Press F5 to see the path of the private session log; the path is also printed when the manager exits. The log records operation requests, confirmations, commands, results, and captured stdout and stderr across the session. Individual operation logs are also kept. By default, logs are under `~/.local/state/dotfiles/dotfiles-manager/`; an absolute `XDG_STATE_HOME` changes that location. Removing the manager leaves the logs and the shared Python and uv modules in place.

In **History & output**, choose **Clear history** and confirm to remove the current session's displayed history and delete saved manager session and operation logs. The current session log is emptied and continues recording. Close other manager sessions first. Deletion cannot be undone; if it fails, some logs may already have been removed.

Typed input and output written directly to the terminal, such as some password prompts, are not captured. Scripts can still print sensitive information; review logs before sharing them.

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

!!! warning "Zsh configuration"
    The dotfiles are designed for Zsh. Install the Zsh module to use the shell configuration:

    ```bash
    ~/.dotfiles/zsh/install.sh
    ```

Installers are designed to be rerun. See the [module catalog](../reference/modules.md) for module-specific caveats and the [configuration reference](../reference/configuration.md) for mise and symlink behavior.

## Uninstall a module

Run the module's uninstaller, replacing `nodejs` with the module directory you want to remove:

```bash
~/.dotfiles/nodejs/uninstall.sh
```

Uninstallers remove the module's declared tools and apps, even if they were installed before the dotfiles. Review the module's contents first; other projects may use the same tools or versions. Shared dependency modules are not uninstalled automatically. The scripts leave `.backup` files and user data in place, but Homebrew cask uninstallers may remove app data or system files and request administrator privileges. Restore a backup manually if you need it.

For mise tools, uninstall requires the module's managed configuration link and removes the selected installed versions. If the link is missing or user-managed, the tools are left alone. A Homebrew package declared by another enabled module is kept until the other module is uninstalled, even if that module was never installed. Older versions can remain, including older Homebrew formula versions. Check the output for anything left behind.

The module's shell integration is disabled for new Zsh sessions. Restart the terminal to apply that change. To enable the module again, rerun its `install.sh`. Uninstallers can be run more than once.

Uninstalling does not undo system preferences or automatically change your login shell. If a module provides your current login shell, choose another shell before removing it.

Some installations cannot be identified safely. The uninstaller reports anything it leaves for manual review. For example, [Jcode](../reference/modules/jcode.md) builds and [Herdr](../reference/modules/herdr.md) plugins are preserved.

## User actions

Use the actions that apply to the modules and features you want.

### After setup

- Check the setup output for errors and restart your terminal. If setup reports a Homebrew problem, run `brew doctor` and review its advice.
- For [tmux](../reference/modules/tmux.md), start tmux and press `prefix+I` to install plugins. On Linux, install a clipboard utility for your display session.
- For the [Zsh configuration](../reference/modules/zsh.md), install eza or GNU `ls` so the `ls` command works.
- For [LazyVim](../reference/modules/lazyvim.md), make Python available before starting Neovim. A Nerd Font and the `gdu` disk-usage tool are optional.

### When needed

- Start an accessible Docker engine before installing the [Docker module](../reference/modules/docker.md).
- Install [Ghostty](../reference/modules/ghostty.md) and its font if they are not already available.
- Review the [Herdr plugin requirements](../reference/modules/herdr.md) before setup, including the plugin sources and the required build and clipboard tools.
- If setup reports a configuration conflict, review the [configuration reference](../reference/configuration.md). For source or asset conflicts, see the [Jcode](../reference/modules/jcode.md) or [Herdr](../reference/modules/herdr.md) guidance.
- To upgrade Node.js or review unused versions, follow the [Node.js guidance](../reference/modules/nodejs.md).
- On macOS, optional steps include [automatic updates](../reference/modules/macos.md), [Brave policies](configure-brave.md), and the [Bitwarden SSH agent](configure-bitwarden-ssh.md).

## OS-specific notes

For macOS-specific steps, see [Apply macOS defaults](configure-macos.md) and [Install Rosetta](install-rosetta.md).
