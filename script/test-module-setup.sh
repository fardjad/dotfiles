#!/usr/bin/env bash
set -eu

repo_dir="$(cd "$(dirname "$0")/.." && pwd -P)"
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

# On Linux, remove only the obsolete link created by previous installers.
home="$test_dir/helper"
mkdir -p "$home/.helper-scripts"
ln -s "$repo_dir/helper-scripts/linux/" "$home/.helper-scripts/linux"
HOME="$home" bash -c 'OSTYPE=linux-gnu; source "$0"' "$repo_dir/helper-scripts/install.sh"
[ "$(readlink "$home/.helper-scripts/common")" = "$repo_dir/helper-scripts/common/" ]
[ ! -L "$home/.helper-scripts/linux" ]
ln -s custom-missing "$home/.helper-scripts/linux"
HOME="$home" bash -c 'OSTYPE=linux-gnu; source "$0"' "$repo_dir/helper-scripts/install.sh"
[ "$(readlink "$home/.helper-scripts/linux")" = custom-missing ]

printf 'Module setup regression tests passed\n'
