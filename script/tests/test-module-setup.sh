#!/usr/bin/env bash
set -eu

repo_dir="$(cd "$(dirname "$0")/../.." && pwd -P)"
test_dir="$(mktemp -d)"
trap 'rm -rf "$test_dir"' EXIT
unset XDG_STATE_HOME XDG_CONFIG_HOME MISE_CONFIG_DIR

mkdir -p "$test_dir/bin"
printf '#!/bin/sh\nexit 0\n' > "$test_dir/bin/jcode"
printf '#!/bin/sh\nexit 0\n' > "$test_dir/bin/mise"
chmod +x "$test_dir/bin/jcode" "$test_dir/bin/mise"
export PATH="$test_dir/bin:$PATH"

# An existing Jcode binary must not prevent configuration setup.
home="$test_dir/jcode"
mkdir -p "$home/.jcode"
printf 'existing config\n' > "$home/.jcode/config.toml"
HOME="$home" bash "$repo_dir/jcode/install.sh"
[ "$(readlink "$home/.jcode/config.toml")" = "$repo_dir/jcode/jcode.symlink/config.toml" ]
[ "$(cat "$home/.jcode/config.toml.backup")" = 'existing config' ]
HOME="$home" bash "$repo_dir/jcode/install.sh"
[ "$(cat "$home/.jcode/config.toml.backup")" = 'existing config' ]

# Neovim data should not block linking a missing configuration.
home="$test_dir/lazyvim"
mkdir -p "$home/.local/share/nvim"
HOME="$home" bash "$repo_dir/lazyvim/install.sh"
[ "$(readlink "$home/.config/nvim")" = "$repo_dir/lazyvim/config.symlink" ]
[ -d "$home/.local/share/nvim" ]

# Existing configurations, including dangling links, must be left alone.
home="$test_dir/lazyvim-existing"
mkdir -p "$home/.config/nvim"
printf 'keep\n' > "$home/.config/nvim/init.lua"
HOME="$home" bash "$repo_dir/lazyvim/install.sh"
[ "$(cat "$home/.config/nvim/init.lua")" = 'keep' ]
home="$test_dir/lazyvim-dangling"
mkdir -p "$home/.config"
ln -s missing "$home/.config/nvim"
HOME="$home" bash "$repo_dir/lazyvim/install.sh"
[ "$(readlink "$home/.config/nvim")" = missing ]

# Helper setup links the common scripts.
home="$test_dir/helper"
HOME="$home" bash -c 'OSTYPE=linux-gnu; source "$0"' "$repo_dir/helper-scripts/install.sh"
[ "$(readlink "$home/.helper-scripts/common")" = "$repo_dir/helper-scripts/common/" ]

# Kubernetes setup links the module configuration.
home="$test_dir/k8s"
mkdir -p "$home/mise/conf.d"
HOME="$home" MISE_CONFIG_DIR="$home/mise" bash "$repo_dir/k8s/install.sh"
[ "$(readlink "$home/mise/conf.d/k8s.toml")" = "$repo_dir/k8s/mise.toml" ]

# An existing user-managed Kubernetes config must be left alone.
home="$test_dir/k8s-conflict"
mkdir -p "$home/mise/conf.d"
printf 'user-managed\n' > "$home/mise/conf.d/k8s.toml"
HOME="$home" MISE_CONFIG_DIR="$home/mise" bash "$repo_dir/k8s/install.sh"
[ "$(cat "$home/mise/conf.d/k8s.toml")" = 'user-managed' ]

# Exercise recommendations with a controlled PATH and without changing the login shell.
bin="$test_dir/action-bin"
mkdir -p "$bin" "$test_dir/action-home"
for tool in dirname mkdir rm ln readlink sed cut awk basename whoami; do
  ln -s "$(command -v "$tool")" "$bin/$tool"
done
cat > "$bin/grep" <<'EOF'
#!/bin/sh
case "$*" in *" /etc/shells") exit 0 ;; esac
exec /usr/bin/grep "$@"
EOF
cat > "$bin/brew" <<'EOF'
#!/bin/sh
if [ "$1" = --prefix ]; then printf '%s\n' "$TEST_BREW_PREFIX"; fi
EOF
cat > "$bin/getent" <<'EOF'
#!/bin/sh
printf 'user:x:1:1::/:%s/bin/zsh\n' "$TEST_BREW_PREFIX"
EOF
cat > "$bin/ls" <<'EOF'
#!/bin/sh
if [ "${TEST_GNU_LS:-0}" = 1 ]; then printf 'ls (GNU coreutils) 1\n'; else exit 1; fi
EOF
cat > "$bin/mise" <<'EOF'
#!/bin/sh
if [ "$1" = -C ]; then
  [ -n "${TEST_MISE_EZA:-}" ] || exit 1
  printf '%s\n' "$TEST_MISE_EZA"
fi
EOF
chmod +x "$bin/grep" "$bin/brew" "$bin/getent" "$bin/ls" "$bin/mise"

run_installer() {
  HOME="$test_dir/action-home" XDG_STATE_HOME="$test_dir/action-state" \
    XDG_CONFIG_HOME="$test_dir/action-config" PATH="$bin" TEST_BREW_PREFIX="$test_dir/brew" \
    /bin/bash -c 'OSTYPE="${TEST_OSTYPE:-linux-gnu}"; source "$0"' "$repo_dir/$1/install.sh"
}
assert_contains() {
  case "$1" in *"$2"*) ;; *) printf 'Expected message: %s\n' "$2" >&2; exit 1 ;; esac
}
assert_omits() {
  case "$1" in *"$2"*) printf 'Unexpected message: %s\n' "$2" >&2; exit 1 ;; esac
}

ls_warning='install eza or GNU ls'
output="$(run_installer zsh)"
assert_contains "$output" "$ls_warning"
printf '#!/bin/sh\nexit 0\n' > "$bin/eza"
chmod +x "$bin/eza"
output="$(run_installer zsh)"
assert_omits "$output" "$ls_warning"
rm "$bin/eza"
printf '#!/bin/sh\nexit 0\n' > "$test_dir/mise-eza"
chmod +x "$test_dir/mise-eza"
export TEST_MISE_EZA="$test_dir/mise-eza"
output="$(run_installer zsh)"
assert_omits "$output" "$ls_warning"
unset TEST_MISE_EZA
export TEST_GNU_LS=1
output="$(run_installer zsh)"
assert_omits "$output" "$ls_warning"
unset TEST_GNU_LS
printf '#!/bin/sh\nexit 0\n' > "$bin/gls"
chmod +x "$bin/gls"
output="$(run_installer zsh)"
assert_omits "$output" "$ls_warning"

output="$(run_installer lazyvim)"
assert_contains "$output" 'optionally install gdu'
printf '#!/bin/sh\nexit 0\n' > "$bin/gdu"
chmod +x "$bin/gdu"
output="$(run_installer lazyvim)"
assert_omits "$output" 'optionally install gdu'
assert_omits "$output" 'already exists, skipping'
rm "$test_dir/action-home/.config/nvim"
mkdir "$test_dir/action-home/.config/nvim"
output="$(run_installer lazyvim)"
assert_contains "$output" 'already exists, skipping'

output="$(run_installer ghostty)"
assert_contains "$output" 'This module only configures Ghostty'
printf '#!/bin/sh\nexit 0\n' > "$bin/ghostty"
chmod +x "$bin/ghostty"
output="$(run_installer ghostty)"
assert_omits "$output" 'This module only configures Ghostty'
rm "$bin/ghostty"
app="$test_dir/action-home/Applications/Ghostty.app/Contents/MacOS"
mkdir -p "$app"
printf '#!/bin/sh\nexit 0\n' > "$app/ghostty"
chmod +x "$app/ghostty"
export TEST_OSTYPE=darwin
output="$(run_installer ghostty)"
assert_omits "$output" 'This module only configures Ghostty'
unset TEST_OSTYPE

printf 'Module setup regression tests passed\n'
