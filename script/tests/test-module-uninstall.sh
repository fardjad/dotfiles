#!/usr/bin/env bash
set -eu

repo_dir="$(cd "$(dirname "$0")/../.." && pwd -P)"
test_dir="$(mktemp -d)"
test_dir="$(cd "$test_dir" && pwd -P)"
trap 'rm -rf "$test_dir"' EXIT

# Copy only the modules under test, so installers and symlink targets are isolated.
fixture="$test_dir/dotfiles"
mkdir -p "$fixture/script" "$fixture/sample/config/plugins" "$fixture/zsh" \
  "$test_dir/bin" "$test_dir/brew/share/antidote"
cp "$repo_dir/script/bootstrap.bash" "$repo_dir/script/module-integration" "$fixture/script/"
cp -R "$repo_dir/starship" "$repo_dir/pkg-config" "$fixture/"
for module in macos macos-personal.optional macos-work.optional terminal-browser; do
  mkdir -p "$fixture/$module"
  cp "$repo_dir/$module/install.sh" "$fixture/$module/"
done
cp "$repo_dir/zsh/zshrc.symlink" "$fixture/zsh/"
printf 'plugin data\n' > "$fixture/sample/config/plugins/user-data"
printf 'sample config\n' > "$fixture/sample/config.conf"
printf 'brew "sample-tool"\n' > "$fixture/sample/Brewfile"
cat > "$fixture/sample/install.sh" << 'EOF'
#!/usr/bin/env bash
set -e
cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_enable
brew_bundle_install
link_file ./config "$HOME/.sample"
link_file ./config.conf "$HOME/.sample.conf"
EOF
cat > "$fixture/sample/uninstall.sh" << 'EOF'
#!/usr/bin/env bash
set -e
cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_disable
unlink_managed "$MODULE_DIR/config" "$HOME/.sample"
unlink_managed "$MODULE_DIR/config.conf" "$HOME/.sample.conf"
uninstall_brew
EOF
printf 'antidote() { :; }\n' > "$test_dir/brew/share/antidote/antidote.zsh"
printf 'export DOTFILES_MODULE_PROBE=loaded\n' > "$fixture/pkg-config/probe.zsh"

# These stand-ins model installed artifacts and reject unexpected operations. They
# never invoke a real package manager, network client, or privileged command.
cat > "$test_dir/bin/mise" << 'EOF'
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
cat > "$test_dir/bin/brew" << 'EOF'
#!/usr/bin/env bash
set -eu
case "${1:-}" in
  --prefix)
    printf '%s\n' "$FAKE_BREW_PREFIX"
    ;;
  bundle)
    [ "${2:-}" = install ] || exit 1
    [ "${FAKE_BREW_BUNDLE_FAIL:-}" != 1 ] || exit 1
    if [ -n "${FAKE_BREW_ARGS_LOG:-}" ]; then
      printf '%s\n' "$@" > "$FAKE_BREW_ARGS_LOG"
    fi
    printf 'installed\n' > "$FAKE_PACKAGES/brew-sample-tool"
    ;;
  list)
    shift
    case "${1:-}" in
      --formula)
        shift
        if [ "${1:-}" = --full-name ]; then shift; fi
        if [ "${1:-}" = sample-tool ]; then
          [ -f "$FAKE_PACKAGES/brew-sample-tool" ]
        elif [ "$#" -eq 0 ]; then
          if [ -f "$FAKE_PACKAGES/brew-sample-tool" ] || [ -f "$FAKE_PACKAGES/brew-sample-tool-older" ]; then
            printf 'sample-tool\n'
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
      'uninstall --formula sample-tool')
        if [ -f "$FAKE_PACKAGES/brew-sample-tool" ]; then
          rm "$FAKE_PACKAGES/brew-sample-tool"
        else
          rm -f "$FAKE_PACKAGES/brew-sample-tool-older"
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
cat > "$test_dir/bin/curl" << 'EOF'
#!/usr/bin/env bash
if [ "${FAKE_CURL_SCRIPT:-}" = fail ]; then
  printf 'exit 7\n'
else
  exit 1
fi
EOF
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

# Upstream pipeline failures are reported without changing the caller's options.
new_home pipeline-failures
# Optional helper arguments retain their boundaries, independently of script arguments.
# shellcheck disable=SC2016
FAKE_BREW_ARGS_LOG="$test_dir/brew-args" bash -c '
  cd "$1/sample"
  source ../script/bootstrap.bash
  brew_bundle_install --file "a file"
' bash "$fixture" ignored
[ "$(cat "$test_dir/brew-args")" = "$(printf '%s\n' bundle install -q --file 'a file')" ]

# User-facing messages treat percent signs and backslashes as literal data.
message='100% \literal'
for helper in info user success; do
  # The child shell receives the fixture, helper, and message as arguments.
  # shellcheck disable=SC2016
  output="$(bash -c 'cd "$1/sample"; source ../script/bootstrap.bash; "$2" "$3"' bash "$fixture" "$helper" "$message")"
  [[ "$output" == *"$message" ]] || exit 1
done
# shellcheck disable=SC2016
if output="$(bash -c 'cd "$1/sample"; source ../script/bootstrap.bash; fail "$2"' bash "$fixture" "$message")"; then
  printf 'fail returned successfully\n' >&2
  exit 1
else
  status=$?
fi
[ "$status" -eq 255 ]
[[ "$output" == *"$message" ]]

if FAKE_BREW_BUNDLE_FAIL=1 bash -c '
  cd "$1/sample"
  source ../script/bootstrap.bash
  set +o pipefail
  if brew_bundle_install; then exit 1; fi
  [[ "$(set -o | grep "^pipefail")" == *off ]]
' bash "$fixture"; then :; else
  printf 'brew pipeline failure or shell option was not handled\n' >&2
  exit 1
fi
if bash -c 'cd "$1/sample"; source ../script/bootstrap.bash; remote_bash_install https://example.invalid/install' bash "$fixture"; then
  printf 'failed download was reported as successful\n' >&2
  exit 1
fi
if FAKE_CURL_SCRIPT=fail bash -c 'cd "$1/sample"; source ../script/bootstrap.bash; remote_bash_install https://example.invalid/install' bash "$fixture"; then
  printf 'failed remote script was reported as successful\n' >&2
  exit 1
fi
# The marker is a historical record of a successful direct installer, not a
# package probe. Failed attempts and shell integration toggles retain it.
new_home lifecycle
bash "$fixture/pkg-config/install.sh"
installed="$XDG_STATE_HOME/dotfiles/installed-modules/pkg-config"
[ -f "$installed" ]
[ ! -s "$installed" ]
bash "$fixture/script/module-integration" pkg-config disable
[ -f "$installed" ]
bash "$fixture/script/module-integration" pkg-config enable
[ -f "$installed" ]
bash "$fixture/pkg-config/uninstall.sh"
[ ! -e "$installed" ]

# Isolated modules exercise process exit, failures, nested installers, existing
# traps and state changes without invoking a package manager.
mkdir -p "$fixture/lifecycle" "$fixture/child"
cat > "$fixture/lifecycle/install.sh" << 'EOF'
#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
source ../script/bootstrap.bash
if [ "${EXISTING_TRAP:-}" = 1 ]; then
  trap ': > "$HOME/trap-ran"' EXIT
fi
module_enable
( : )
if [ "${EXPECT_MARKER:-}" != 1 ]; then [ ! -e "$installed_marker" ]; fi
: > "$HOME/install-ran"
if [ "${RUN_CHILD:-}" = 1 ]; then bash "$DOTFILES/child/install.sh"; fi
if [ "${INSTALL_RACE:-}" = 1 ]; then
  mkdir -p "$installed_dir"
  ln -s "$HOME/user-data" "$installed_marker"
fi
if [ "${UNSAFE_PROGRESS:-}" = 1 ]; then
  mkdir -p "$progress_dir"
  ln -s "$HOME/user-data" "$progress"
fi
if [ "${FAIL_INSTALL:-}" = 1 ]; then exit 17; fi
EOF
cat > "$fixture/lifecycle/uninstall.sh" << 'EOF'
#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_disable
: > "$HOME/uninstall-ran"
if [ "${FAIL_UNINSTALL:-}" = 1 ]; then exit 23; fi
EOF
cat > "$fixture/child/install.sh" << 'EOF'
#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_enable
EOF
new_home lifecycle-failures
installed="$XDG_STATE_HOME/dotfiles/installed-modules/lifecycle"
if RUN_CHILD=1 FAIL_INSTALL=1 bash "$fixture/lifecycle/install.sh"; then
  exit 1
else
  [ "$?" -eq 17 ]
fi
[ ! -e "$installed" ]
[ -f "$XDG_STATE_HOME/dotfiles/installed-modules/child" ]
bash "$fixture/lifecycle/install.sh"
[ -f "$installed" ]
mkdir -p "$XDG_STATE_HOME/dotfiles/uninstall-progress"
printf 'completed removal\n' > "$XDG_STATE_HOME/dotfiles/uninstall-progress/lifecycle"
if EXPECT_MARKER=1 FAIL_INSTALL=1 bash "$fixture/lifecycle/install.sh"; then
  exit 1
else
  [ "$?" -eq 17 ]
fi
[ -f "$installed" ]
[ "$(cat "$XDG_STATE_HOME/dotfiles/uninstall-progress/lifecycle")" = 'completed removal' ]
if FAIL_UNINSTALL=1 bash "$fixture/lifecycle/uninstall.sh"; then
  exit 1
else
  [ "$?" -eq 23 ]
fi
[ -f "$installed" ]
bash "$fixture/lifecycle/uninstall.sh"
[ ! -e "$installed" ]
if EXISTING_TRAP=1 bash "$fixture/lifecycle/install.sh"; then exit 1; fi
[ -f "$HOME/trap-ran" ]
[ ! -e "$installed" ]

# Unsupported platforms and unmanaged mise configurations are skips, not new
# installation records; a previous historical record is not revoked either.
new_home lifecycle-platform
for module in macos macos-personal.optional macos-work.optional terminal-browser; do
  installed="$XDG_STATE_HOME/dotfiles/installed-modules/$module"
  bash -c 'OSTYPE=linux-gnu; source "$1"' "$fixture/$module/install.sh" "$fixture/$module/install.sh"
  [ ! -e "$installed" ]
  mkdir -p "$(dirname "$installed")"
  : > "$installed"
  bash -c 'OSTYPE=linux-gnu; source "$1"' "$fixture/$module/install.sh" "$fixture/$module/install.sh"
  [ -f "$installed" ]
done
new_home lifecycle-unmanaged-mise
mkdir -p "$MISE_CONFIG_DIR/conf.d"
printf 'user config\n' > "$MISE_CONFIG_DIR/conf.d/starship.toml"
installed="$XDG_STATE_HOME/dotfiles/installed-modules/starship"
bash "$fixture/starship/install.sh"
[ ! -e "$installed" ]
[ ! -e "$FAKE_PACKAGES/mise-starship" ]
mkdir -p "$(dirname "$installed")"
: > "$installed"
mkdir -p "$XDG_STATE_HOME/dotfiles/uninstall-progress"
printf 'retained progress\n' > "$XDG_STATE_HOME/dotfiles/uninstall-progress/starship"
bash "$fixture/starship/install.sh"
[ -f "$installed" ]
[ "$(cat "$MISE_CONFIG_DIR/conf.d/starship.toml")" = 'user config' ]
[ "$(cat "$XDG_STATE_HOME/dotfiles/uninstall-progress/starship")" = 'retained progress' ]

# Refuse unsafe files and directories before installer/uninstaller side effects,
# and detect a symlink introduced after the initial validation at exit.
for kind in file symlink dangling directory; do
  new_home "lifecycle-unsafe-$kind"
  installed="$XDG_STATE_HOME/dotfiles/installed-modules/lifecycle"
  mkdir -p "$(dirname "$installed")"
  printf 'user data\n' > "$HOME/user-data"
  case "$kind" in
    file) printf 'user data\n' > "$installed" ;;
    symlink) ln -s "$HOME/user-data" "$installed" ;;
    dangling) ln -s "$HOME/missing" "$installed" ;;
    directory) mkdir "$installed" ;;
  esac
  if bash "$fixture/lifecycle/install.sh"; then exit 1; fi
  if bash "$fixture/lifecycle/uninstall.sh"; then exit 1; fi
  [ ! -e "$HOME/install-ran" ] && [ ! -e "$HOME/uninstall-ran" ]
  [ "$(cat "$HOME/user-data")" = 'user data' ]
  case "$kind" in
    file) [ "$(cat "$installed")" = 'user data' ] ;;
    symlink | dangling) [ -L "$installed" ] ;;
    directory) [ -d "$installed" ] ;;
  esac
done
new_home lifecycle-unsafe-directory
mkdir -p "$XDG_STATE_HOME/dotfiles" "$HOME/user-dir"
ln -s "$HOME/user-dir" "$XDG_STATE_HOME/dotfiles/installed-modules"
if bash "$fixture/lifecycle/install.sh"; then exit 1; fi
if bash "$fixture/lifecycle/uninstall.sh"; then exit 1; fi
[ ! -e "$HOME/install-ran" ] && [ ! -e "$HOME/uninstall-ran" ]
[ ! -e "$HOME/user-dir/lifecycle" ]
new_home lifecycle-race
printf 'user data\n' > "$HOME/user-data"
if INSTALL_RACE=1 bash "$fixture/lifecycle/install.sh"; then exit 1; fi
[ -L "$XDG_STATE_HOME/dotfiles/installed-modules/lifecycle" ]
[ "$(cat "$HOME/user-data")" = 'user data' ]
new_home lifecycle-cleanup-failure
printf 'user data\n' > "$HOME/user-data"
installed="$XDG_STATE_HOME/dotfiles/installed-modules/lifecycle"
if UNSAFE_PROGRESS=1 bash "$fixture/lifecycle/install.sh"; then exit 1; fi
[ ! -e "$installed" ]
[ "$(cat "$HOME/user-data")" = 'user data' ]
rm "$XDG_STATE_HOME/dotfiles/uninstall-progress/lifecycle"
bash "$fixture/lifecycle/install.sh"
if EXPECT_MARKER=1 UNSAFE_PROGRESS=1 bash "$fixture/lifecycle/install.sh"; then exit 1; fi
[ -f "$installed" ]
[ "$(cat "$HOME/user-data")" = 'user data' ]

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
[ ! -e "$XDG_STATE_HOME/dotfiles/uninstall-progress/starship" ]
[ -f "$FAKE_PACKAGES/mise-starship" ]

# Unmanaged destination files, live symlinks, and dangling symlinks survive.
for kind in file symlink dangling; do
  new_home "unmanaged-$kind"
  case "$kind" in
    file) printf 'mine\n' > "$HOME/.starship" ;;
    symlink)
      mkdir -p "$HOME/my-config"
      ln -s "$HOME/my-config" "$HOME/.starship"
      ;;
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
printf '#!/usr/bin/env bash\n' > "$fixture/partial/install.sh"
cat > "$fixture/partial/mise.toml" << 'EOF'
[tools]
"github:starship/starship" = "latest"
"github:example/tool" = "latest"
EOF
cat > "$fixture/partial/uninstall.sh" << 'EOF'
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
# Simulate a marker from the old format, then toggle integration without losing
# the successful removal record needed to protect the older version on retry.
cat "$XDG_STATE_HOME/dotfiles/uninstall-progress/partial" > "$XDG_STATE_HOME/dotfiles/disabled-modules/partial"
rm "$XDG_STATE_HOME/dotfiles/uninstall-progress/partial"
bash "$fixture/script/module-integration" partial disable
grep -F -x 'mise github:starship/starship' "$XDG_STATE_HOME/dotfiles/disabled-modules/partial" > /dev/null
bash "$fixture/script/module-integration" partial enable
bash "$fixture/script/module-integration" partial disable
bash "$fixture/script/module-integration" partial enable
bash "$fixture/partial/uninstall.sh"
[ -f "$FAKE_PACKAGES/mise-starship-older" ]
[ ! -e "$FAKE_PACKAGES/mise-second" ]
[ ! -L "$MISE_CONFIG_DIR/conf.d/partial.toml" ]

# Brew removes the declared formula, not shared dependencies or user data.
new_home brew-roundtrip
printf 'shared dependency\n' > "$FAKE_PACKAGES/brew-shared"
bash "$fixture/sample/install.sh"
[ -f "$FAKE_PACKAGES/brew-sample-tool" ]
[ "$(readlink "$HOME/.sample")" = "$fixture/sample/config" ]
bash "$fixture/sample/uninstall.sh"
[ ! -e "$FAKE_PACKAGES/brew-sample-tool" ]
[ "$(cat "$FAKE_PACKAGES/brew-shared")" = 'shared dependency' ]
[ "$(cat "$fixture/sample/config/plugins/user-data")" = 'plugin data' ]
[ ! -L "$HOME/.sample" ]
[ ! -L "$HOME/.sample.conf" ]
bash "$fixture/sample/uninstall.sh"

# A failed second formula is retryable without uninstalling an older keg of
# the formula already removed successfully in the first attempt.
new_home brew-partial
printf '\nbrew "jq"\n' >> "$fixture/sample/Brewfile"
printf 'latest\n' > "$FAKE_PACKAGES/brew-sample-tool"
printf 'older\n' > "$FAKE_PACKAGES/brew-sample-tool-older"
printf 'installed\n' > "$FAKE_PACKAGES/brew-jq"
if FAKE_BREW_FAIL_JQ=1 bash "$fixture/sample/uninstall.sh"; then
  printf 'partial Brew failure was not reported\n' >&2
  exit 1
fi
[ ! -e "$FAKE_PACKAGES/brew-sample-tool" ]
[ -f "$FAKE_PACKAGES/brew-sample-tool-older" ]
[ -f "$FAKE_PACKAGES/brew-jq" ]
bash "$fixture/sample/uninstall.sh"
[ -f "$FAKE_PACKAGES/brew-sample-tool-older" ]
[ ! -e "$FAKE_PACKAGES/brew-jq" ]
bash "$fixture/sample/uninstall.sh"
[ -f "$FAKE_PACKAGES/brew-sample-tool-older" ]

# Shared formula ownership passes to the last module; retries must not remove
# the remaining older keg after that module uninstalls the current one.
new_home brew-shared-modules
for module in shared-first shared-last; do
  mkdir -p "$fixture/$module"
  printf '#!/usr/bin/env bash\n' > "$fixture/$module/install.sh"
  printf 'brew "shared-test"\n' > "$fixture/$module/Brewfile"
  cat > "$fixture/$module/uninstall.sh" << 'EOF'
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
bash "$fixture/script/module-integration" shared-last disable
bash "$fixture/shared-first/uninstall.sh"
[ -f "$FAKE_PACKAGES/brew-shared-test" ]
[ -f "$FAKE_PACKAGES/brew-shared-test-older" ]
bash "$fixture/shared-first/uninstall.sh"
# A released shared item stays released even if its module is enabled later.
cat "$XDG_STATE_HOME/dotfiles/uninstall-progress/shared-first" > "$XDG_STATE_HOME/dotfiles/disabled-modules/shared-first"
rm "$XDG_STATE_HOME/dotfiles/uninstall-progress/shared-first"
bash "$fixture/script/module-integration" shared-first enable
bash "$fixture/script/module-integration" shared-last enable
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
cat > "$HOME/.zshenv" << 'EOF'
brew() { "$BREW_STUB" "$@"; }
EOF
shell_probe() {
  # The probe variable belongs to the child zsh environment.
  # shellcheck disable=SC2016
  env -i HOME="$HOME" USER="$(id -un)" TERM=xterm PATH="$PATH" \
    XDG_CONFIG_HOME="$XDG_CONFIG_HOME" XDG_STATE_HOME="$XDG_STATE_HOME" \
    XDG_DATA_HOME="$XDG_DATA_HOME" MISE_CONFIG_DIR="$MISE_CONFIG_DIR" \
    FAKE_PACKAGES="$FAKE_PACKAGES" FAKE_BREW_PREFIX="$FAKE_BREW_PREFIX" BREW_STUB="$test_dir/bin/brew" \
    "$zsh_bin" -ic 'print -r -- "${DOTFILES_MODULE_PROBE:-disabled}"' < /dev/null
}
[ "$(shell_probe)" = loaded ]
bash "$fixture/script/module-integration" pkg-config disable
[ "$(shell_probe)" = disabled ]
bash "$fixture/script/module-integration" pkg-config enable
[ "$(shell_probe)" = loaded ]
bash "$fixture/pkg-config/uninstall.sh"
[ -f "$XDG_STATE_HOME/dotfiles/disabled-modules/pkg-config" ]
[ "$(shell_probe)" = disabled ]
bash "$fixture/pkg-config/install.sh"
[ ! -e "$XDG_STATE_HOME/dotfiles/disabled-modules/pkg-config" ]
[ "$(shell_probe)" = loaded ]

# Unsafe markers and non-module paths are rejected without changing user data.
printf 'user data\n' > "$HOME/user-data"
ln -s "$HOME/user-data" "$XDG_STATE_HOME/dotfiles/disabled-modules/pkg-config"
if bash "$fixture/script/module-integration" pkg-config enable; then exit 1; fi
if bash "$fixture/script/module-integration" pkg-config disable; then exit 1; fi
[ "$(cat "$HOME/user-data")" = 'user data' ]
[ -L "$XDG_STATE_HOME/dotfiles/disabled-modules/pkg-config" ]
rm "$XDG_STATE_HOME/dotfiles/disabled-modules/pkg-config"
ln -s "$HOME/user-data" "$XDG_STATE_HOME/dotfiles/uninstall-progress/pkg-config"
if bash "$fixture/script/module-integration" pkg-config enable; then exit 1; fi
if bash "$fixture/script/module-integration" pkg-config disable; then exit 1; fi
[ "$(cat "$HOME/user-data")" = 'user data' ]
rm "$XDG_STATE_HOME/dotfiles/uninstall-progress/pkg-config"
mkdir -p "$fixture/shell space.optional"
printf '#!/usr/bin/env bash\n' > "$fixture/shell space.optional/install.sh"
bash "$fixture/script/module-integration" 'shell space.optional' disable
bash "$fixture/script/module-integration" 'shell space.optional' enable
ln -s "$fixture/pkg-config" "$fixture/linked-module"
if bash "$fixture/script/module-integration" linked-module disable; then exit 1; fi
rm "$fixture/linked-module"
if bash "$fixture/script/module-integration" ../pkg-config disable; then exit 1; fi
if bash "$fixture/script/module-integration" script disable; then exit 1; fi

# Empty or relative XDG_STATE_HOME follows the XDG fallback under HOME.
XDG_STATE_HOME=relative
export XDG_STATE_HOME
bash "$fixture/pkg-config/uninstall.sh"
[ -f "$HOME/.local/state/dotfiles/disabled-modules/pkg-config" ]
[ "$(shell_probe)" = disabled ]
bash "$fixture/pkg-config/install.sh"
[ ! -e "$HOME/.local/state/dotfiles/disabled-modules/pkg-config" ]
[ -f "$HOME/.local/state/dotfiles/installed-modules/pkg-config" ]
[ "$(shell_probe)" = loaded ]
XDG_STATE_HOME=''
export XDG_STATE_HOME
bash "$fixture/pkg-config/uninstall.sh"
[ ! -e "$HOME/.local/state/dotfiles/installed-modules/pkg-config" ]
[ -f "$HOME/.local/state/dotfiles/disabled-modules/pkg-config" ]
[ "$(shell_probe)" = disabled ]
bash "$fixture/pkg-config/install.sh"
[ ! -e "$HOME/.local/state/dotfiles/disabled-modules/pkg-config" ]
[ -f "$HOME/.local/state/dotfiles/installed-modules/pkg-config" ]
[ "$(shell_probe)" = loaded ]

printf 'Module uninstall regression tests passed\n'
