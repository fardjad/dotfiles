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

# A source build must find the mise-managed tools without shell activation.
fixture="$test_dir/jcode-source-fixture"
home="$test_dir/jcode-source-home"
mkdir -p "$fixture/script" "$fixture/jcode" "$fixture/bin" "$home/.jcode/source/.git"
cp "$repo_dir/script/bootstrap.bash" "$fixture/script/"
cp "$repo_dir/jcode/install.sh" "$fixture/jcode/"
cp -R "$repo_dir/jcode/jcode.symlink" "$fixture/jcode/"
for tool in python bun just rust; do
  mkdir -p "$fixture/$tool" "$fixture/tools/$tool/bin"
  printf '#!/bin/sh\nexit 0\n' > "$fixture/$tool/install.sh"
  chmod +x "$fixture/$tool/install.sh"
done
cat > "$fixture/bin/mise" << 'EOF'
#!/bin/sh
[ "$1" = -C ] && shift 2
[ "$1" = which ] && shift
case "$1" in
  python3) printf '%s/python/bin/python3\n' "$TEST_TOOLS" ;;
  bun) printf '%s/bun/bin/bun\n' "$TEST_TOOLS" ;;
  just) printf '%s/just/bin/just\n' "$TEST_TOOLS" ;;
  cargo) printf '%s/rust/bin/cargo\n' "$TEST_TOOLS" ;;
  *) exit 1 ;;
esac
EOF
cat > "$fixture/bin/git" << 'EOF'
#!/bin/sh
[ "$1" = -C ] && shift 2
case "$1" in
  status) exit 0 ;;
  branch) printf 'personalized\n' ;;
  *) exit 1 ;;
esac
EOF
cat > "$fixture/tools/just/bin/just" << 'EOF'
#!/bin/sh
[ "$1" = install-patched-version ] || exit 1
[ "$(command -v python3)" = "$TEST_TOOLS/python/bin/python3" ] || exit 1
[ "$(command -v bun)" = "$TEST_TOOLS/bun/bin/bun" ] || exit 1
[ "$(command -v cargo)" = "$TEST_TOOLS/rust/bin/cargo" ] || exit 1
printf 'built\n' > "$HOME/.jcode/built"
EOF
cat > "$fixture/tools/bun/bin/bun" << 'EOF'
#!/bin/sh
[ "$1" = tools/scripts/setup_assets.ts ] || exit 1
printf 'assets\n' > "$HOME/.jcode/assets"
EOF
printf '#!/bin/sh\nexit 0\n' > "$fixture/tools/python/bin/python3"
printf '#!/bin/sh\nexit 0\n' > "$fixture/tools/rust/bin/cargo"
chmod +x "$fixture/bin/"* "$fixture/tools/"*/bin/*
HOME="$home" TEST_TOOLS="$fixture/tools" PATH="$fixture/bin:/usr/bin:/bin" /bin/bash "$fixture/jcode/install.sh"
[ "$(cat "$home/.jcode/built")" = built ]
[ "$(cat "$home/.jcode/assets")" = assets ]

# Herdr plugin builds must find the managed Cargo without shell activation.
home="$test_dir/herdr-source-home"
mkdir -p "$fixture/herdr" "$fixture/tools/herdr/bin" "$home"
cp "$repo_dir/herdr/install.sh" "$repo_dir/herdr/install-plugins.py" "$repo_dir/herdr/mise.toml" "$fixture/herdr/"
cp -R "$repo_dir/herdr/herdr.symlink" "$fixture/herdr/"
cat > "$fixture/bin/mise" << 'EOF'
#!/bin/sh
if [ "$1" = --yes ]; then [ "$2" = install ] && exit 0; exit 1; fi
if [ "$1" = -C ]; then shift 2; fi
[ "$1" = which ] && shift
case "$1" in
  python3) printf '%s/python/bin/python3\n' "$TEST_TOOLS" ;;
  cargo) printf '%s/rust/bin/cargo\n' "$TEST_TOOLS" ;;
  herdr) printf '%s/herdr/bin/herdr\n' "$TEST_TOOLS" ;;
  *) exit 1 ;;
esac
EOF
cat > "$fixture/tools/python/bin/python3" << 'EOF'
#!/bin/sh
[ "$1" = ./install-plugins.py ] || exit 1
[ "$(command -v cargo)" = "$TEST_TOOLS/rust/bin/cargo" ] || exit 1
[ "$HERDR_BIN" = "$TEST_TOOLS/herdr/bin/herdr" ] || exit 1
printf 'plugins\n' > "$HOME/plugins-installed"
EOF
printf '#!/bin/sh\nexit 0\n' > "$fixture/tools/herdr/bin/herdr"
chmod +x "$fixture/bin/mise" "$fixture/tools/python/bin/python3" "$fixture/tools/herdr/bin/herdr"
HOME="$home" TEST_TOOLS="$fixture/tools" PATH="$fixture/bin:/usr/bin:/bin" /bin/bash "$fixture/herdr/install.sh"
[ "$(cat "$home/plugins-installed")" = plugins ]

# Neovim data should not block linking a missing configuration.
home="$test_dir/lazyvim"
mkdir -p "$home/.local/share/nvim"
HOME="$home" bash "$repo_dir/lazyvim/install.sh"
[ "$(readlink "$home/.config/nvim")" = "$repo_dir/lazyvim/config.symlink" ]
[ "$(readlink "$home/.config/mise/conf.d/tree-sitter-cli.toml")" = "$repo_dir/tree-sitter-cli/mise.toml" ]
[ -d "$home/.local/share/nvim" ]

# Existing configurations, including dangling links, must be left alone.
home="$test_dir/lazyvim-existing"
mkdir -p "$home/.config/nvim"
printf 'keep\n' > "$home/.config/nvim/init.lua"
HOME="$home" bash "$repo_dir/lazyvim/install.sh"
[ "$(cat "$home/.config/nvim/init.lua")" = 'keep' ]
[ "$(readlink "$home/.config/mise/conf.d/tree-sitter-cli.toml")" = "$repo_dir/tree-sitter-cli/mise.toml" ]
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

# Exercise installers with a controlled PATH and without changing the login shell.
bin="$test_dir/action-bin"
zsh_fixture="$test_dir/zsh-fixture"
mkdir -p "$bin" "$test_dir/action-home" "$zsh_fixture/script"
cp "$repo_dir/script/bootstrap.bash" "$zsh_fixture/script/"
cp -R "$repo_dir/eza" "$repo_dir/rust" "$zsh_fixture/"
mkdir -p "$zsh_fixture/zsh"
cp "$repo_dir/zsh/install.sh" "$repo_dir/zsh/Brewfile" "$repo_dir/zsh/zshrc.symlink" "$repo_dir/zsh/zsh_plugins.txt.symlink" "$zsh_fixture/zsh/"
cp -R "$repo_dir/zsh/fsh.symlink" "$zsh_fixture/zsh/"
for tool in bash chmod dirname mkdir rm ln readlink sed cut awk basename whoami; do
  ln -s "$(command -v "$tool")" "$bin/$tool"
done
cat > "$bin/grep" << 'EOF'
#!/bin/sh
case "$*" in *" /etc/shells") exit 0 ;; esac
exec /usr/bin/grep "$@"
EOF
cat > "$bin/brew" << 'EOF'
#!/bin/sh
if [ "$1" = --prefix ]; then printf '%s\n' "$TEST_BREW_PREFIX"; fi
EOF
cat > "$bin/getent" << 'EOF'
#!/bin/sh
printf 'user:x:1:1::/:%s/bin/zsh\n' "$TEST_BREW_PREFIX"
EOF
cat > "$bin/mise" << 'EOF'
#!/bin/sh
if [ "$*" = '--yes install cargo:eza' ]; then
  [ "${TEST_EZA_FAIL:-0}" != 1 ] || exit 1
  mkdir -p "$HOME/.local/share/mise/shims"
  printf '#!/bin/sh\nprintf "eza installed\\n"\n' > "$HOME/.local/share/mise/shims/eza"
  chmod +x "$HOME/.local/share/mise/shims/eza"
fi
EOF
chmod +x "$bin/grep" "$bin/brew" "$bin/getent" "$bin/mise"

run_installer() {
  local root="$repo_dir"
  [ "$1" != zsh ] || root="$zsh_fixture"
  HOME="$test_dir/action-home" XDG_STATE_HOME="$test_dir/action-state" \
    XDG_CONFIG_HOME="$test_dir/action-config" PATH="$bin" TEST_BREW_PREFIX="$test_dir/brew" \
    /bin/bash -c 'OSTYPE="${TEST_OSTYPE:-linux-gnu}"; source "$0"' "$root/$1/install.sh"
}
assert_contains() {
  case "$1" in
    *"$2"*) ;;
    *)
      printf 'Expected message: %s\n' "$2" >&2
      exit 1
      ;;
  esac
}
assert_omits() {
  case "$1" in
    *"$2"*)
      printf 'Unexpected message: %s\n' "$2" >&2
      exit 1
      ;;
  esac
}

# Zsh setup provides the listing tool even when the incoming PATH has none.
output="$(run_installer zsh)"
[ "$(readlink "$test_dir/action-config/mise/conf.d/eza.toml")" = "$(readlink -f "$zsh_fixture/eza/mise.toml")" ]
[ "$("$test_dir/action-home/.local/share/mise/shims/eza")" = 'eza installed' ]
output="$(run_installer zsh)"
export TEST_EZA_FAIL=1
if run_installer zsh > /dev/null 2>&1; then
  printf 'Zsh installation succeeded after eza installation failed\n' >&2
  exit 1
fi
unset TEST_EZA_FAIL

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
