#!/usr/bin/env bash
set -eu

repo_dir="$(cd "$(dirname "$0")/../.." && pwd -P)"
test_dir="$(mktemp -d)"
trap 'rm -rf "$test_dir"' EXIT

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

printf 'Module setup regression tests passed\n'
