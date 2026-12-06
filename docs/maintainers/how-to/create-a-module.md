# Create a module

Use this guide to add an installable top-level module for macOS and Ubuntu, including WSL and Codespaces. Check the [setup runner](https://github.com/fardjad/dotfiles/blob/master/script/setup) and [shared helpers](https://github.com/fardjad/dotfiles/blob/master/script/bootstrap.bash) for current behavior. Existing installers are examples, not necessarily conventions.

## Choose a home and an installer

Choose a short top-level directory name for the software or configuration it owns. Group related tools and avoid declaring a tool in multiple modules. Include only the files needed:

```text
example/
  install.sh
  uninstall.sh          # removes declared packages and managed configuration
  upgrade.sh            # optional dedicated upgrade
  mise.toml             # mise-managed tools, if needed
  Brewfile              # Homebrew-managed packages, if needed
  config.symlink/       # managed configuration, if needed
  path.zsh              # shell integration, if needed
```

Create `example/install.sh` with this working starting point:

```bash
#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source "../script/bootstrap.bash"
```

Change directory before sourcing bootstrap, which captures the module directory for relative symlink sources. Call mise and Brew helpers from the module directory; return there first if an earlier step changed directories.

Call `module_enable` after sourcing bootstrap so installing the module re-enables its shell integration. Add an executable `uninstall.sh` that reverses this module's installation steps. For a module with a managed link and mise tools:

!!! note "Why is the `EXIT` trap reserved?"
The lifecycle helpers use it to record successful installs and uninstalls. Do not replace their trap. Run cleanup that needs its own `EXIT` trap in a separate subprocess so the lifecycle record remains accurate.

```bash
#!/usr/bin/env bash
set -e
cd "$(dirname "$0")"
source ../script/bootstrap.bash

module_disable
unlink_managed ./config.symlink "$HOME/.config/example"
uninstall_mise
```

Use `uninstall_brew` for the module's Brewfile and put any module-specific cleanup in its own script. Uninstallers must preserve unmanaged files and shared dependency modules and be safe to rerun. Homebrew cask uninstallers can have additional effects.

Make the installer executable with `chmod +x example/install.sh` and commit the executable bit. Setup installs the module manager first, then discovers other `install.sh` files at most two directory levels below the repository root. It runs each script with stdin from `/dev/null`, so installers must be noninteractive.
Setup excludes `*.optional/install.sh`; name the directory `example.optional` to run its installer only explicitly. For a direct run, use `./example/install.sh` or `bash example/install.sh` (substituting the optional directory name when applicable).

| Operation                   | Script or behavior                                                                                                                                  |
| --------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| Standard setup              | Discovers `install.sh` files up to two directory levels deep, excluding `*.optional/install.sh`.                                                    |
| Explicit optional install   | Run the optional module's installer directly. Its top-level `*.zsh` files can still load independently of installer discovery.                      |
| Upgrade through the manager | Runs `upgrade.sh` if present; otherwise reruns `install.sh`. Use a dedicated upgrade script when installation does not perform the intended update. |
| Disable shell integration   | Zsh excludes directories matching `*.disable*`.                                                                                                     |

The upgrade script may also be run directly with Bash.

## Select an installation source

Prefer mise for versioned CLI tools and runtimes. Declare them in the owning module's `mise.toml` and call `mise_install_module` without arguments from that directory. For example, the [Node module](https://github.com/fardjad/dotfiles/blob/master/nodejs/mise.toml) uses:

```toml
[tools]
node = { version = "lts", auto_update = true }
```

The module config determines tools and versions. Enable `auto_update = true` for each managed tool; mise checks at its configured interval and stays within the version request. Automatic updates do not run module upgrade scripts. Keep non-declarative post-install steps in the installer and shell integration in `*.zsh` files.
Mise is a user-installed prerequisite; `mise_install_module` checks that it is on `PATH`. Setup checks Git, curl, Bash and sudo, and may install Homebrew on Codespaces if missing.

Prefer a mise core backend. Before choosing any backend, verify release asset names, archive layout and executable paths for the intended platforms, including macOS and Linux on arm64 and x64 where applicable. Use a third-party backend or tool repository only if maintained by the software's author or maintainer.
Guard platform-specific steps and document limitations. The [Kubernetes configuration](https://github.com/fardjad/dotfiles/blob/master/k8s/mise.toml) demonstrates platform-specific URLs and aliases; verify new assets independently.

Use Homebrew for casks, taps, shell or system integration, and packages without a suitable, trustworthy mise backend or compatible asset. Put Brew-managed packages in the owning module's `Brewfile` and call `brew_bundle_install` from that directory.
A module can use both managers for different packages, as [golang](https://github.com/fardjad/dotfiles/blob/master/golang/install.sh) does, but must not declare the same package in mise. Homebrew is a prerequisite outside the Codespaces bootstrap exception.

See the [helper reference](../reference/installer-helpers.md) for mise fragment paths and tool discovery. Never overwrite or symlink the user's global mise `config.toml`.

## Add configuration and shell integration

Store managed configuration in a `*.symlink` directory. Create the destination parent and call `link_file` with a source relative to the module directory and an explicit destination:

```bash
mkdir -p "$HOME/.config"
link_file "./config.symlink" "$HOME/.config/example"
```

Check that the source and any individual files named in calls exist. See the [helper reference](../reference/installer-helpers.md) for backup and dangling-link behavior. To leave all existing configuration untouched, including dangling symlinks, check `-e` **or** `-L` before calling `link_file`, as [LazyVim](https://github.com/fardjad/dotfiles/blob/master/lazyvim/install.sh) does.

Put shell setup in focused files such as `path.zsh`, `init.zsh`, `aliases.zsh` and `completion.zsh`. [zshrc](https://github.com/fardjad/dotfiles/blob/master/zsh/zshrc.symlink) loads top-level module `*.zsh` files, excluding `node_modules`, `script` and disabled directories. It loads `path.zsh` first, other files next, and `completion.zsh` after `compinit`.
Mise shims select versions but do not apply environment variables or directory-change hooks. Use `mise exec -- <command>` for the full mise environment, and `mise reshim` after installing global executables outside mise when needed.

For a configurable global-executable root, use the active mise installation and add only its `bin` directory to `PATH`. See [Bun's path setup](https://github.com/fardjad/dotfiles/blob/master/bun/path.zsh) for the guarded `mise where` pattern; do not create a separate legacy root.

## Use the shared helpers safely

See [Use installer helpers](use-installer-helpers.md) for examples and the [helper reference](../reference/installer-helpers.md) for contracts and side effects. Use `remote_bash_install` for remote shell installers.

Check for an existing command or directory before an imperative install and explain skipped work. Keep independent configuration steps independent: [Jcode](https://github.com/fardjad/dotfiles/blob/master/jcode/install.sh) links configuration before skipping an installed binary. Make reruns safe and preserve user-owned files. `set -e` does not expose every pipeline failure.

## Validate and document the change

Use `just --list` for all repository checks. Common commands run from the repository root:

| Command                    | Purpose                                                                 |
| -------------------------- | ----------------------------------------------------------------------- |
| `just check`               | Run formatting and lint checks on a filtered working-tree snapshot.     |
| `just format` / `just fix` | Apply formatting / apply supported lint fixes and formatting.           |
| `just test`                | Run isolated test suites discovered throughout the snapshot.            |
| `just docs-check`          | Build the documentation with strict checks.                             |
| `just test-startup`        | Check the host Zsh startup; requires Zsh, mise, Homebrew, and antidote. |

The image definition, runner, tests, and repository-specific settings are in `superlinter/`; configure exclusions and additional Zsh files in `superlinter/config.toml`.

The Super-Linter-based image formats Markdown, JSON, JSONC, YAML, shell, Python, Lua, and TOML. Linting includes ShellCheck, native Zsh syntax, Ruff, luacheck, JSON and JSONC validation, markdownlint, yamllint, actionlint, offline zizmor, Hadolint, conflict-marker and executable-bit checks, Gitleaks, codespell, and TOML syntax validation.
Gitleaks scans the snapshot, not Git history or excluded files; zizmor skips online-only audits. Lint findings and spelling suggestions are not all automatically fixable. `shfmt` does not support every valid Zsh construct and may reject a file that passes `zsh -n`.

`just test` discovers Python files named `test*.py` or `*_test.py` and shell scripts named `test*.sh` or `*_test.sh` throughout the snapshot. Name only isolated test suites this way; installers are not tests.
The Zsh startup test uses mise and antidote with an isolated Homebrew prefix; `just test-startup` separately checks the host installation and requires Zsh, mise, Homebrew, and antidote. `just docs-check` runs the strict Zensical build in the image.

GitHub Actions runs the same formatting, lint, and isolated test checks before starting any installation test. The reusable `Checks` workflow can also be run manually on its own.

GitHub Actions use commit SHA pins. Dependabot opens weekly pull requests to update them.

Checks require Git, Python 3.11 or later, Just, and a running Docker or Podman engine. The runner detects either; set `CONTAINER_RUNTIME` to choose one explicitly. The first run builds the image and downloads dependencies. `just build-linter-image` refreshes the latest base image and tools; regular checks reuse the existing image.
Versions are not pinned, so rebuilds may produce different results. The image runs as `linux/amd64`; on ARM64, use Rosetta where available. Gitleaks may crash under QEMU emulation.

Lint and format snapshots include maintained LazyVim files but exclude its generated lockfile and LazyVim-managed metadata, as listed in `superlinter/config.toml`. All snapshots exclude Git-ignored untracked files, symlinks, and `.env`-prefixed files. Fixes are copied back only for files that have not changed since the snapshot.
Install the replacement pre-commit hook with `just install-hooks`; this sets the repository's local `core.hooksPath`.

1. Run `bash -n` on `example/install.sh` and other changed shell scripts. Check the `Brewfile`, local `mise.toml`, symlink sources, referenced commands and URLs, platform guards, and executable bit.
2. Run focused tests for the changed behavior. Add regression coverage for uncovered bugs and uncertain edges where useful, including first and repeat runs, existing user configuration, and dangling links where relevant. Use temporary homes and stub commands or isolate external state; tests must not install packages or overwrite the real home.
   [script/tests/test-module-setup.sh](https://github.com/fardjad/dotfiles/blob/master/script/tests/test-module-setup.sh) demonstrates this. Unset inherited mise and XDG config paths so its temporary homes isolate mise configuration:

   ```bash
   env -u MISE_CONFIG_DIR -u XDG_CONFIG_HOME bash script/tests/test-module-setup.sh
   ```

   For Zsh/mise startup changes, [zsh/test-mise-startup.sh](https://github.com/fardjad/dotfiles/blob/master/zsh/test-mise-startup.sh) uses a temporary home and requires local `mise`, `zsh` and Homebrew/antidote.

3. Run a targeted installer only when its installation, network, configuration and privilege effects are intended. Do not run `script/setup` for routine validation: it can install or upgrade software across all non-optional modules.
4. Update user-facing documentation with installations, optional status, prerequisites, platform limitations, configuration destinations, side effects, and any relevant manual steps and rerun behavior.

## Test an installation in a VM

Install [Multipass](https://canonical.com/multipass), Git, Python 3.11 or newer, and Just on the host. Run `just test-vm` from the repository root. It creates a VM using Multipass's latest Ubuntu LTS image and the host architecture, with 4 CPUs, 8 GB of memory, and a 60 GB disk. Provisioning and installation download packages and source code.

The VM receives a copy of the working tree, including uncommitted changes, rather than a host filesystem mount. The copy excludes Git-ignored files, dotenv files, and common secret filenames. Filename filters cannot detect secrets embedded in source or stored under other names; review the checkout before running the test.

Cloud-init installs the documented prerequisites and Podman. Its Docker-compatible system socket is available only inside the VM; membership in its `docker` group grants root-equivalent access there. The test runs the full bulk installer and checks the Docker CLI and interactive Zsh. Setup output is saved in `~/.local/state/dotfiles/` inside the VM. Provisioning output is in `/var/log/cloud-init-output.log`.

The runner prints the VM name and keeps the VM on success or failure. Use `multipass shell <name>` to inspect it and `multipass delete <name>` to remove it when finished. To immediately free its disk space on Multipass versions that retain deleted instances, use `multipass delete --purge <name>` instead. This test does not exercise macOS or WSL-specific behavior.

The `VM installation` GitHub Actions workflow runs the Multipass test on GitHub's latest x86-64 Ubuntu runner for pushes, pull requests, and manual runs. The runner label may lag the latest Ubuntu LTS; the VM uses Multipass's latest LTS image.
Ubuntu ARM runs the same installer and smoke checks directly on a versioned Ubuntu LTS hosted runner because GitHub does not provide nested KVM there. Update its runner label when a newer LTS is available.

GitHub's latest macOS ARM runner runs the standard installers and an interactive Zsh check directly, excluding the Docker module because a local Linux container engine requires nested virtualization. The job preconfigures the runner's login shell to avoid an interactive password prompt; it does not test changing the login shell.
The direct tests use runner images with preinstalled tools, not clean VMs. Each job removes unused preinstalled SDKs from its disposable runner to make room. Runner and VM state is discarded after the job; output and failure diagnostics are in the workflow log. WSL is not tested.
