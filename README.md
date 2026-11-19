## Fardjad's dotfiles

### Synopsis

This repository contains my no-frills modular
[dotfiles](https://wiki.archlinux.org/title/Dotfiles).
I use these dotfiles on the latest version of
[macOS](https://www.apple.com/macos) and [Ubuntu](https://ubuntu.com). [WSL](https://learn.microsoft.com/en-us/windows/wsl/about) and [Codespaces](https://docs.github.com/en/codespaces/overview) are supported too.

This repository includes an automated installer script that uses
[homebrew](https://brew.sh) to install packages on macOS and various Linux
distributions.

### Installation

The following software packages are required to run the setup script.

| Dependency                                | Purpose                                                                     |
| ----------------------------------------- | --------------------------------------------------------------------------- |
| [git](https://git-scm.com)                | Required for cloning this repository                                        |
| [curl](https://curl.haxx.se)              | Used for downloading files from the web                                     |
| [bash](https://www.gnu.org/software/bash) | Required for running the installer script                                   |
| [brew](https://brew.sh)                   | Required for installing packages on macOS or Linux                          |
| [mise](https://mise.jdx.dev/)             | Required for modules that declare tools in `mise.toml`; install it yourself |
| [sudo](https://www.sudo.ws)               | Required by the installer script to run some commands as root               |

Make sure the dependencies are installed, and clone the repository:

```bash
git clone https://github.com/fardjad/dotfiles.git ~/.dotfiles
```

#### Install Everything

You can choose to install all of the modules by running the following command:

```bash
~/.dotfiles/script/setup
```

#### Install Modules Selectively

If you don’t want to install everything, you can run the installer script of
each module individually. After installing mise yourself, each module installer
links its local `mise.toml` and installs the tools declared there. For example:

```bash
~/.dotfiles/nodejs/install.sh
```

Keep in mind that these dotfiles are designed to work with `zsh`, so it’s highly
recommended to have the zsh module installed anyways:

```bash
~/.dotfiles/zsh/install.sh
```

Running the installer scripts multiple times is safe. In most cases it will
update the installed packages to the latest version.

The Jcode installer links its configuration even when Jcode is already installed.
The LazyVim installer preserves an existing Neovim configuration, but can link
the managed configuration when only Neovim's data directory exists.

### OS Specific Notes

#### macOS

- (optional) In order to set macOS defaults run the following:

  ```bash
  [ -d ~/.dotfiles ] && ~/.dotfiles/macos/setup-macos.sh || echo >&2 'You must clone the repository first!'
  ```

- (Apple Silicon) Run the following to enable Rosetta:

  ```bash
  softwareupdate --install-rosetta
  ```

#### Linux

Make sure the distro zsh package is installed. A `/etc/zprofile` is needed to load the scripts in `/etc/profile.d/` globally

### Credits

The directory structure of this repository is inspired by
[carlos' dotfiles](https://github.com/caarlos0/dotfiles)
