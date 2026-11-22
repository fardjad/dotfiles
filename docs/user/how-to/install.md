# Install the dotfiles

These dotfiles support macOS, Ubuntu, WSL, and Codespaces. The shell configuration uses Zsh.

## Prerequisites

Install Git, curl, Bash, sudo, [Homebrew](https://brew.sh), and [mise](https://mise.jdx.dev/). If Homebrew is missing in Codespaces, setup installs it along with build tools and GCC, and configures the `en_US.UTF-8` locale using sudo. Install mise yourself.

On Linux, install the distribution's Zsh package. A `/etc/zprofile` is needed to load scripts in `/etc/profile.d/` globally.

## Install all modules

Clone the repository and run setup:

```bash
git clone https://github.com/fardjad/dotfiles.git ~/.dotfiles
~/.dotfiles/script/setup
```

Setup runs non-optional module installers without interactive input and may install or upgrade software. A failing `brew doctor` produces a warning but does not stop setup. Restart the terminal afterward.

Full setup requires a running, accessible Docker engine. It may add Bash and Zsh to `/etc/shells` and change your login shell to Zsh. Install selected modules instead to avoid these changes.

## Install selected modules

Run a module's installer directly, for example:

```bash
~/.dotfiles/nodejs/install.sh
```

Install the Zsh module to use the shell configuration:

```bash
~/.dotfiles/zsh/install.sh
```

Installers are designed to be rerun. See the [module catalog](../reference/modules.md) for module-specific caveats and the [configuration reference](../reference/configuration.md) for mise and symlink behavior.

For macOS-specific steps, see [Apply macOS defaults](configure-macos.md) and [Install Rosetta](install-rosetta.md).
