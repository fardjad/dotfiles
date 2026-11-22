# Use installer helpers

These recipes belong in a module's `install.sh`, after changing to the module directory and sourcing the shared helpers:

```bash
cd "$(dirname "$0")"
source "../script/bootstrap.bash"
```

For complete contracts and side effects, see the [installer helper reference](../reference/installer-helpers.md).

## Check a prerequisite

```bash
if ! check_command python3; then
  fail "python3 is required"
fi

info "Checking configuration"
success "Python is available"
user "Restart the terminal to apply changes"
```

Use constant messages: the message helpers treat their argument as a `printf` format string.

## Install a Homebrew bundle

Put packages in the module's `Brewfile`:

```ruby
brew "tmux"
```

Call the helper from that directory:

```bash
brew_bundle_install
```

## Install mise tools

Declare tools in the module's `mise.toml`:

```toml
[tools]
node = "lts"
```

Call the helper from that directory:

```bash
mise_install_module
```

The helper does not install tools when an unmanaged module config already exists. Its tool-name parser also excludes subtable-only declarations; see the [reference](../reference/installer-helpers.md#mise_install_module).

## Link configuration

Create the destination parent and link the module's `config.symlink` directory:

```bash
mkdir -p "$HOME/.config"
link_file "./config.symlink" "$HOME/.config/example"
```

An existing destination may be moved to `.backup`. Check the [reference](../reference/installer-helpers.md#link_file) before linking over user configuration.

## Run a remote installer

Set `installer_url` to a reviewed, trusted URL. The helper forwards additional arguments to the downloaded script:

```bash
remote_bash_install "$installer_url" "$@"
```

See the [pipeline caveats](../reference/installer-helpers.md#remote_bash_install) before relying on its exit status.

## Guard platform-specific steps

```bash
if is_mac; then
  info "Running on macOS"
fi

if is_codespaces; then
  info "Running in Codespaces"
fi
```

With `set -u`, define `CODESPACES` before calling `is_codespaces`.
