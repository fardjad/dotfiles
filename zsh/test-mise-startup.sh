#!/usr/bin/env bash
set -eu

repo_dir="$(cd "$(dirname "$0")/.." && pwd -P)"
mise_bin="$(command -v mise)"
zsh_bin="$(command -v zsh)"
brew_prefix="${TEST_BREW_PREFIX:-$(brew --prefix)}"
test_dir="$(mktemp -d)"
trap 'rm -rf "$test_dir"' EXIT

home="$test_dir/home"
mkdir -p "$home/.local/bin" "$home/.config/mise" "$test_dir/node-one/bin" "$test_dir/node-two/bin" \
  "$test_dir/bun-one/bin" "$test_dir/bun-two/bin" "$test_dir/project"
ln -s "$mise_bin" "$home/.local/bin/mise"
ln -s "$repo_dir/zsh/zshrc.symlink" "$home/.zshrc"
: > "$home/.zsh_plugins.txt"
cat > "$home/.zshenv" << 'EOF'
brew() {
  case "$*" in
    --prefix) printf '%s\n' "$TEST_BREW_PREFIX" ;;
    '--prefix antidote') printf '%s/opt/antidote\n' "$TEST_BREW_PREFIX" ;;
    *) return 1 ;;
  esac
}
EOF
printf '[tools]\nnode = "1.0.0"\nbun = "1.0.0"\n' > "$home/.config/mise/config.toml"
# The generated executables read the project variable when invoked.
# shellcheck disable=SC2016
printf '#!/bin/sh\nprintf "one:%%s\\n" "${MISE_TEST_PROJECT:-unset}"\n' > "$test_dir/node-one/bin/node"
# shellcheck disable=SC2016
printf '#!/bin/sh\nprintf "two:%%s\\n" "${MISE_TEST_PROJECT:-unset}"\n' > "$test_dir/node-two/bin/node"
printf '#!/bin/sh\necho bun-one\n' > "$test_dir/bun-one/bin/bun"
printf '#!/bin/sh\necho bun-two\n' > "$test_dir/bun-two/bin/bun"
chmod +x "$test_dir/node-one/bin/node" "$test_dir/node-two/bin/node" "$test_dir/bun-one/bin/bun" "$test_dir/bun-two/bin/bun"
printf '[tools]\nnode = "2.0.0"\nbun = "2.0.0"\n[env]\nMISE_TEST_PROJECT = "project"\n' > "$test_dir/project/mise.toml"

cat > "$test_dir/check.zsh" << 'EOF'
unique_path=("${(@u)path}")
(( ${#path} == ${#unique_path} )) || { print -u2 'duplicate PATH entries'; return 1; }
(( ${path[(i)/usr/local/bin]} < ${path[(i)/usr/bin]} )) || { print -u2 'inherited PATH order changed'; return 1; }
[[ -z "${MISE_TEST_PROJECT:-}" ]] || return 1
case ":$PATH:" in
  *":$TEST_DIR/node-one/bin:"*|*":$TEST_DIR/node-two/bin:"*) return 1 ;;
esac
[[ "$(node)" == 'one:unset' ]] || return 1
[[ "$(bun)" == 'bun-one' && "$(bun-global-test)" == 'global' ]] || return 1
cd "$TEST_DIR/project" || return 1
[[ "$(node)" == 'two:project' && "$(bun)" == 'bun-two' && -z "${MISE_TEST_PROJECT:-}" ]] || return 1
EOF

cd "$home"
mise_env=(env -i HOME="$home" PATH=/usr/local/bin:/usr/bin:/bin MISE_OFFLINE=1)
"${mise_env[@]}" "$mise_bin" link node@1.0.0 "$test_dir/node-one"
"${mise_env[@]}" "$mise_bin" link node@2.0.0 "$test_dir/node-two"
"${mise_env[@]}" "$mise_bin" link bun@1.0.0 "$test_dir/bun-one"
"${mise_env[@]}" "$mise_bin" link bun@2.0.0 "$test_dir/bun-two"
"${mise_env[@]}" "$mise_bin" reshim
printf '#!/bin/sh\necho global\n' > "$test_dir/bun-one/bin/bun-global-test"
chmod +x "$test_dir/bun-one/bin/bun-global-test"

test_env=(HOME="$home" USER="$(id -un)" TERM=xterm PATH="$home/.local/bin:/usr/local/bin:/usr/bin:/bin:$home/.local/bin:/usr/bin"
TEST_BREW_PREFIX="$brew_prefix" TEST_DIR="$test_dir" TEST_ZSH_BIN="$zsh_bin"
MISE_TRUSTED_CONFIG_PATHS="$test_dir" MISE_OFFLINE=1 HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_ANALYTICS=1)
# These commands expand variables in the child zsh environment.
# shellcheck disable=SC2016
env -i "${test_env[@]}" "$zsh_bin" -ic 'source "$TEST_DIR/check.zsh"' < /dev/null
# shellcheck disable=SC2016
env -i "${test_env[@]}" "$zsh_bin" -fc '
  eval "$("$HOME/.local/bin/mise" activate zsh)"
  [[ -n "${__MISE_DIFF:-}" ]] || exit 1
  exec "$TEST_ZSH_BIN" -ic '\''source "$TEST_DIR/check.zsh"'\''
' < /dev/null
