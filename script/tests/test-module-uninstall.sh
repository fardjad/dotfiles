#!/usr/bin/env bash
set -eu

repo_dir="$(cd "$(dirname "$0")/../.." && pwd -P)"
test_dir="$(mktemp -d)"
test_dir="$(cd "$test_dir" && pwd -P)"
trap 'rm -rf "$test_dir"' EXIT

# Copy only the modules under test, so installers and symlink targets are isolated.
fixture="$test_dir/dotfiles"
mkdir -p "$fixture/script" "$fixture/tmux/tmux.symlink/plugins/tpm" "$fixture/zsh" \
  "$test_dir/bin" "$test_dir/brew/share/antidote"
cp "$repo_dir/script/bootstrap.bash" "$fixture/script/"
cp -R "$repo_dir/starship" "$repo_dir/pkg-config" "$fixture/"
cp "$repo_dir/tmux/install.sh" "$repo_dir/tmux/uninstall.sh" "$repo_dir/tmux/Brewfile" \
  "$repo_dir/tmux/tmux.conf.symlink" "$fixture/tmux/"
cp "$repo_dir/zsh/zshrc.symlink" "$fixture/zsh/"
printf 'plugin data\n' > "$fixture/tmux/tmux.symlink/plugins/tpm/user-data"
printf 'antidote() { :; }\n' > "$test_dir/brew/share/antidote/antidote.zsh"
printf 'export DOTFILES_MODULE_PROBE=loaded\n' > "$fixture/pkg-config/probe.zsh"

# These stand-ins model installed artifacts and reject unexpected operations. They
# never invoke a real package manager, network client, or privileged command.
cat > "$test_dir/bin/mise" <<'EOF'
#!/usr/bin/env bash
set -eu
if [ "${1:-}" = -C ]; then
  shift 2
fi
if [ "${1:-}" = --yes ]; then
  shift
fi
case "${1:-}" in
  install)
    shift
    [ "$*" = 'github:starship/starship' ] || exit 1
    printf '1.0.0\n' > "$FAKE_PACKAGES/mise-starship"
    ;;
  ls)
    [ "${FAKE_MISE_UNAVAILABLE:-}" != 1 ] || exit 1
    if [ -f "$FAKE_PACKAGES/mise-starship" ]; then
      printf 'github:starship/starship 1.0.0 /tmp/mise.toml latest\n'
    elif [ -f "$FAKE_PACKAGES/mise-starship-older" ]; then
      printf 'github:starship/starship 0.9.0 /tmp/mise.toml latest\n'
    fi
    if [ -f "$FAKE_PACKAGES/mise-second" ]; then
      printf 'github:example/tool 1.0.0 /tmp/mise.toml latest\n'
    fi
    ;;
  uninstall)
    shift
    case "$*" in
      github:starship/starship@1.0.0) rm -f "$FAKE_PACKAGES/mise-starship" ;;
      github:starship/starship@0.9.0) rm -f "$FAKE_PACKAGES/mise-starship-older" ;;
      github:example/tool@1.0.0)
        [ "${FAKE_MISE_FAIL_SECOND:-}" != 1 ] || exit 1
        rm -f "$FAKE_PACKAGES/mise-second"
        ;;
      *) exit 1 ;;
    esac
    ;;
  activate|deactivate) ;;
  *) printf 'unexpected mise command: %s\n' "$*" >&2; exit 1 ;;
esac
EOF
cat > "$test_dir/bin/brew" <<'EOF'
#!/usr/bin/env bash
set -eu
case "${1:-}" in
  --prefix)
    printf '%s\n' "$FAKE_BREW_PREFIX"
    ;;
  bundle)
    [ "${2:-}" = install ] || exit 1
    printf 'installed\n' > "$FAKE_PACKAGES/brew-tmux"
    ;;
  list)
    shift
    case "${1:-}" in
      --formula)
        shift
        if [ "${1:-}" = --full-name ]; then shift; fi
        if [ "${1:-}" = tmux ]; then
          [ -f "$FAKE_PACKAGES/brew-tmux" ]
        elif [ "$#" -eq 0 ]; then
          if [ -f "$FAKE_PACKAGES/brew-tmux" ] || [ -f "$FAKE_PACKAGES/brew-tmux-older" ]; then
            printf 'tmux\n'
          fi
          [ ! -f "$FAKE_PACKAGES/brew-jq" ] || printf 'jq\n'
          if [ -f "$FAKE_PACKAGES/brew-shared-test" ] || [ -f "$FAKE_PACKAGES/brew-shared-test-older" ]; then
            printf 'shared-test\n'
          fi
          printf 'shared-dependency\n'
        else
          exit 1
        fi
        ;;
      --cask)
        shift
        if [ "${1:-}" = --full-name ]; then shift; fi
        [ "$#" -eq 0 ]
        ;;
      *) exit 1 ;;
    esac
    ;;
  uninstall)
    [ "${HOMEBREW_NO_AUTOREMOVE:-}" = 1 ] || exit 1
    [ "${HOMEBREW_NO_INSTALL_CLEANUP:-}" = 1 ] || exit 1
    case "$*" in
      'uninstall --formula tmux')
        if [ -f "$FAKE_PACKAGES/brew-tmux" ]; then
          rm "$FAKE_PACKAGES/brew-tmux"
        else
          rm -f "$FAKE_PACKAGES/brew-tmux-older"
        fi
        ;;
      'uninstall --formula jq')
        [ "${FAKE_BREW_FAIL_JQ:-}" != 1 ] || exit 1
        rm -f "$FAKE_PACKAGES/brew-jq"
        ;;
      'uninstall --formula shared-test')
        if [ -f "$FAKE_PACKAGES/brew-shared-test" ]; then
          rm "$FAKE_PACKAGES/brew-shared-test"
        else
          rm -f "$FAKE_PACKAGES/brew-shared-test-older"
        fi
        ;;
      *) exit 1 ;;
    esac
    ;;
  tap) [ "$#" -eq 1 ] ;;
  *) printf 'unexpected brew command: %s\n' "$*" >&2; exit 1 ;;
esac
EOF
for command in git curl sudo; do
  printf '#!/bin/sh\nprintf "unexpected %s invocation\\n" >&2\nexit 1\n' "$command" > "$test_dir/bin/$command"
done
chmod +x "$test_dir/bin/"*

export PATH="$test_dir/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export FAKE_BREW_PREFIX="$test_dir/brew"
export CODESPACES=''
new_home() {
  HOME="$test_dir/$1"
  XDG_CONFIG_HOME="$HOME/config"
  XDG_STATE_HOME="$HOME/state"
  XDG_DATA_HOME="$HOME/data"
  MISE_CONFIG_DIR="$XDG_CONFIG_HOME/mise"
  FAKE_PACKAGES="$HOME/packages"
  export HOME XDG_CONFIG_HOME XDG_STATE_HOME XDG_DATA_HOME MISE_CONFIG_DIR FAKE_PACKAGES
  mkdir -p "$HOME" "$FAKE_PACKAGES"
}

# A mise install owns its configuration link and tool, not an edited backup or
# unrelated data. A second uninstall is a successful no-op.
new_home mise-roundtrip
mkdir -p "$HOME/.starship" "$HOME/data/unrelated"
printf 'previous config\n' > "$HOME/.starship/config.toml"
printf 'user data\n' > "$HOME/data/unrelated/data"
bash "$fixture/starship/install.sh"
[ "$(readlink "$HOME/.starship")" = "$fixture/starship/starship.symlink" ]
[ "$(readlink "$MISE_CONFIG_DIR/conf.d/starship.toml")" = "$fixture/starship/mise.toml" ]
[ -f "$FAKE_PACKAGES/mise-starship" ]
printf '0.9.0\n' > "$FAKE_PACKAGES/mise-starship-older"
printf 'edited backup\n' > "$HOME/.starship.backup/config.toml"
bash "$fixture/starship/uninstall.sh"
[ ! -e "$HOME/.starship" ]
[ ! -L "$HOME/.starship" ]
[ ! -e "$MISE_CONFIG_DIR/conf.d/starship.toml" ]
[ ! -L "$MISE_CONFIG_DIR/conf.d/starship.toml" ]
[ ! -e "$FAKE_PACKAGES/mise-starship" ]
[ "$(cat "$FAKE_PACKAGES/mise-starship-older")" = '0.9.0' ]
[ "$(cat "$HOME/.starship.backup/config.toml")" = 'edited backup' ]
[ "$(cat "$HOME/data/unrelated/data")" = 'user data' ]
[ -f "$XDG_STATE_HOME/dotfiles/disabled-modules/starship" ]
bash "$fixture/starship/uninstall.sh"
[ "$(cat "$FAKE_PACKAGES/mise-starship-older")" = '0.9.0' ]
[ "$(cat "$HOME/.starship.backup/config.toml")" = 'edited backup' ]

# The installer enables a previously uninstalled module again.
bash "$fixture/starship/install.sh"
[ ! -e "$XDG_STATE_HOME/dotfiles/disabled-modules/starship" ]
[ -f "$FAKE_PACKAGES/mise-starship" ]

# Unmanaged destination files, live symlinks, and dangling symlinks survive.
for kind in file symlink dangling; do
  new_home "unmanaged-$kind"
  case "$kind" in
    file) printf 'mine\n' > "$HOME/.starship" ;;
    symlink) mkdir -p "$HOME/my-config"; ln -s "$HOME/my-config" "$HOME/.starship" ;;
    dangling) ln -s "$HOME/missing-config" "$HOME/.starship" ;;
  esac
  bash "$fixture/starship/uninstall.sh"
  case "$kind" in
    file) [ "$(cat "$HOME/.starship")" = mine ] ;;
    symlink) [ "$(readlink "$HOME/.starship")" = "$HOME/my-config" ] ;;
    dangling) [ "$(readlink "$HOME/.starship")" = "$HOME/missing-config" ] ;;
  esac
done

# Even a dangling owned link remains identifiable by its link target.
new_home owned-dangling
ln -s "$fixture/starship/starship.symlink" "$HOME/.starship"
mv "$fixture/starship/starship.symlink" "$fixture/starship/source-away"
bash "$fixture/starship/uninstall.sh"
[ ! -L "$HOME/.starship" ]
mv "$fixture/starship/source-away" "$fixture/starship/starship.symlink"

# An unmanaged mise config makes package ownership ambiguous. Do not uninstall
# its tool, including when the config is an unrelated dangling symlink.
for kind in file dangling; do
  new_home "mise-conflict-$kind"
  mkdir -p "$MISE_CONFIG_DIR/conf.d"
  printf '1.0.0\n' > "$FAKE_PACKAGES/mise-starship"
  config="$MISE_CONFIG_DIR/conf.d/starship.toml"
  case "$kind" in
    file) printf 'user config\n' > "$config" ;;
    dangling) ln -s "$HOME/missing.toml" "$config" ;;
  esac
  FAKE_MISE_UNAVAILABLE=1 bash "$fixture/starship/uninstall.sh"
  [ -f "$FAKE_PACKAGES/mise-starship" ]
  case "$kind" in
    file) [ "$(cat "$config")" = 'user config' ] ;;
    dangling) [ "$(readlink "$config")" = "$HOME/missing.toml" ] ;;
  esac
done

# A missing managed link cannot prove ownership of installed versions. Keep
# them and succeed safely; restoring the link permits a successful retry.
new_home mise-retry
bash "$fixture/starship/install.sh"
rm "$MISE_CONFIG_DIR/conf.d/starship.toml"
printf 'shared tool\n' > "$FAKE_PACKAGES/mise-shared"
FAKE_MISE_UNAVAILABLE=1 bash "$fixture/starship/uninstall.sh"
[ -f "$FAKE_PACKAGES/mise-starship" ]
[ "$(cat "$FAKE_PACKAGES/mise-shared")" = 'shared tool' ]
ln -s "$fixture/starship/mise.toml" "$MISE_CONFIG_DIR/conf.d/starship.toml"
bash "$fixture/starship/uninstall.sh"
[ ! -e "$FAKE_PACKAGES/mise-starship" ]
[ "$(cat "$FAKE_PACKAGES/mise-shared")" = 'shared tool' ]
bash "$fixture/starship/uninstall.sh"

# A module with neither its managed link nor any installed version is absent.
new_home mise-absent
FAKE_MISE_UNAVAILABLE=1 bash "$fixture/starship/uninstall.sh"
FAKE_MISE_UNAVAILABLE=1 bash "$fixture/starship/uninstall.sh"
[ -f "$XDG_STATE_HOME/dotfiles/disabled-modules/starship" ]

# A partially completed mise uninstall must not consume the next older
# version when a failed second tool is retried.
new_home mise-partial
mkdir -p "$fixture/partial" "$MISE_CONFIG_DIR/conf.d"
cat > "$fixture/partial/mise.toml" <<'EOF'
[tools]
"github:starship/starship" = "latest"
"github:example/tool" = "latest"
EOF
cat > "$fixture/partial/uninstall.sh" <<'EOF'
#!/usr/bin/env bash
set -e
cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_disable
uninstall_mise
EOF
ln -s "$fixture/partial/mise.toml" "$MISE_CONFIG_DIR/conf.d/partial.toml"
printf '1.0.0\n' > "$FAKE_PACKAGES/mise-starship"
printf '0.9.0\n' > "$FAKE_PACKAGES/mise-starship-older"
printf '1.0.0\n' > "$FAKE_PACKAGES/mise-second"
if FAKE_MISE_FAIL_SECOND=1 bash "$fixture/partial/uninstall.sh"; then
  printf 'partial mise failure was not reported\n' >&2
  exit 1
fi
[ ! -e "$FAKE_PACKAGES/mise-starship" ]
[ -f "$FAKE_PACKAGES/mise-starship-older" ]
[ -f "$FAKE_PACKAGES/mise-second" ]
[ -L "$MISE_CONFIG_DIR/conf.d/partial.toml" ]
bash "$fixture/partial/uninstall.sh"
[ -f "$FAKE_PACKAGES/mise-starship-older" ]
[ ! -e "$FAKE_PACKAGES/mise-second" ]
[ ! -L "$MISE_CONFIG_DIR/conf.d/partial.toml" ]

# Brew removes the declared formula, not shared dependencies or user data.
new_home brew-roundtrip
printf 'shared dependency\n' > "$FAKE_PACKAGES/brew-shared"
bash "$fixture/tmux/install.sh"
[ -f "$FAKE_PACKAGES/brew-tmux" ]
[ "$(readlink "$HOME/.tmux")" = "$fixture/tmux/tmux.symlink" ]
bash "$fixture/tmux/uninstall.sh"
[ ! -e "$FAKE_PACKAGES/brew-tmux" ]
[ "$(cat "$FAKE_PACKAGES/brew-shared")" = 'shared dependency' ]
[ "$(cat "$fixture/tmux/tmux.symlink/plugins/tpm/user-data")" = 'plugin data' ]
[ ! -L "$HOME/.tmux" ]
[ ! -L "$HOME/.tmux.conf" ]
bash "$fixture/tmux/uninstall.sh"

# A failed second formula is retryable without uninstalling an older keg of
# the formula already removed successfully in the first attempt.
new_home brew-partial
printf '\nbrew "jq"\n' >> "$fixture/tmux/Brewfile"
printf 'latest\n' > "$FAKE_PACKAGES/brew-tmux"
printf 'older\n' > "$FAKE_PACKAGES/brew-tmux-older"
printf 'installed\n' > "$FAKE_PACKAGES/brew-jq"
if FAKE_BREW_FAIL_JQ=1 bash "$fixture/tmux/uninstall.sh"; then
  printf 'partial Brew failure was not reported\n' >&2
  exit 1
fi
[ ! -e "$FAKE_PACKAGES/brew-tmux" ]
[ -f "$FAKE_PACKAGES/brew-tmux-older" ]
[ -f "$FAKE_PACKAGES/brew-jq" ]
bash "$fixture/tmux/uninstall.sh"
[ -f "$FAKE_PACKAGES/brew-tmux-older" ]
[ ! -e "$FAKE_PACKAGES/brew-jq" ]
bash "$fixture/tmux/uninstall.sh"
[ -f "$FAKE_PACKAGES/brew-tmux-older" ]

# Shared formula ownership passes to the last module; retries must not remove
# the remaining older keg after that module uninstalls the current one.
new_home brew-shared-modules
for module in shared-first shared-last; do
  mkdir -p "$fixture/$module"
  printf 'brew "shared-test"\n' > "$fixture/$module/Brewfile"
  cat > "$fixture/$module/uninstall.sh" <<'EOF'
#!/usr/bin/env bash
set -e
cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_disable
uninstall_brew
EOF
done
printf 'latest\n' > "$FAKE_PACKAGES/brew-shared-test"
printf 'older\n' > "$FAKE_PACKAGES/brew-shared-test-older"
bash "$fixture/shared-first/uninstall.sh"
[ -f "$FAKE_PACKAGES/brew-shared-test" ]
[ -f "$FAKE_PACKAGES/brew-shared-test-older" ]
bash "$fixture/shared-first/uninstall.sh"
[ -f "$FAKE_PACKAGES/brew-shared-test" ]
bash "$fixture/shared-last/uninstall.sh"
[ ! -e "$FAKE_PACKAGES/brew-shared-test" ]
[ -f "$FAKE_PACKAGES/brew-shared-test-older" ]
bash "$fixture/shared-first/uninstall.sh"
[ -f "$FAKE_PACKAGES/brew-shared-test-older" ]

# Exercise the actual zsh loader with a shell-only module and isolated HOME.
# The probe is an ordinary module fragment; it exposes whether it was sourced.
new_home shell-loader
zsh_bin="$(command -v zsh)"
ln -s "$fixture/zsh/zshrc.symlink" "$HOME/.zshrc"
: > "$HOME/.zsh_plugins.txt"
mkdir -p "$HOME/.local/bin"
ln -s "$test_dir/bin/mise" "$HOME/.local/bin/mise"
cat > "$HOME/.zshenv" <<'EOF'
brew() { "$BREW_STUB" "$@"; }
EOF
shell_probe() {
  env -i HOME="$HOME" USER="$(id -un)" TERM=xterm PATH="$PATH" \
    XDG_CONFIG_HOME="$XDG_CONFIG_HOME" XDG_STATE_HOME="$XDG_STATE_HOME" \
    XDG_DATA_HOME="$XDG_DATA_HOME" MISE_CONFIG_DIR="$MISE_CONFIG_DIR" \
    FAKE_PACKAGES="$FAKE_PACKAGES" FAKE_BREW_PREFIX="$FAKE_BREW_PREFIX" BREW_STUB="$test_dir/bin/brew" \
    "$zsh_bin" -ic 'print -r -- "${DOTFILES_MODULE_PROBE:-disabled}"' </dev/null
}
[ "$(shell_probe)" = loaded ]
bash "$fixture/pkg-config/uninstall.sh"
[ -f "$XDG_STATE_HOME/dotfiles/disabled-modules/pkg-config" ]
[ "$(shell_probe)" = disabled ]
bash "$fixture/pkg-config/install.sh"
[ ! -e "$XDG_STATE_HOME/dotfiles/disabled-modules/pkg-config" ]
[ "$(shell_probe)" = loaded ]

# Empty or relative XDG_STATE_HOME follows the XDG fallback under HOME.
XDG_STATE_HOME=relative
export XDG_STATE_HOME
bash "$fixture/pkg-config/uninstall.sh"
[ -f "$HOME/.local/state/dotfiles/disabled-modules/pkg-config" ]
[ "$(shell_probe)" = disabled ]
bash "$fixture/pkg-config/install.sh"
[ ! -e "$HOME/.local/state/dotfiles/disabled-modules/pkg-config" ]
[ "$(shell_probe)" = loaded ]
XDG_STATE_HOME=''
export XDG_STATE_HOME
bash "$fixture/pkg-config/uninstall.sh"
[ -f "$HOME/.local/state/dotfiles/disabled-modules/pkg-config" ]
[ "$(shell_probe)" = disabled ]
bash "$fixture/pkg-config/install.sh"
[ ! -e "$HOME/.local/state/dotfiles/disabled-modules/pkg-config" ]
[ "$(shell_probe)" = loaded ]

printf 'Module uninstall regression tests passed\n'
