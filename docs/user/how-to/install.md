# Install the dotfiles

These dotfiles support macOS, Ubuntu, WSL, and Codespaces. The shell configuration uses Zsh.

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

Uninstallers remove the module's declared tools and apps, even if they were installed before the dotfiles. Review the module's contents first; other projects may use the same tools or versions. Shared dependency modules are not uninstalled automatically.
The scripts leave `.backup` files and user data in place, but Homebrew cask uninstallers may remove app data or system files and request administrator privileges. Restore a backup manually if you need it.

For mise tools, uninstall requires the module's managed configuration link and removes the selected installed versions. If the link is missing or user-managed, the tools are left alone. A Homebrew package declared by another enabled module is kept until the other module is uninstalled, even if that module was never installed.
Older versions can remain, including older Homebrew formula versions. Check the output for anything left behind.

The module's shell integration is disabled for new Zsh sessions. Restart the terminal to apply that change. To enable the module again, rerun its `install.sh`. Uninstallers can be run more than once.

Uninstalling does not undo system preferences. The Zsh uninstaller switches a Homebrew Zsh login shell to a system shell before removing it. Other login shells are left unchanged. See the [Zsh reference](../reference/modules/zsh.md) for requirements and recovery.

Some installations cannot be identified safely. The uninstaller reports anything it leaves for manual review. For example, [Jcode](../reference/modules/jcode.md) builds and [Herdr](../reference/modules/herdr.md) plugins are preserved.

## User actions

Use the actions that apply to the modules and features you want.

### After setup

- Check the setup output for errors and restart your terminal. If setup reports a Homebrew problem, run `brew doctor` and review its advice.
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
