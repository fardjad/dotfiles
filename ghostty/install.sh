#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source "../script/bootstrap.bash"
module_enable

if is_mac; then
  config_dir="$HOME/Library/Application Support/com.mitchellh.ghostty"
else
  config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/ghostty"
fi

mkdir -p "$config_dir"
link_file "./ghostty.symlink/config.ghostty" "$config_dir/config.ghostty"
user "This module only configures Ghostty. Install it for your OS: https://ghostty.org/docs/install (or use the macos module on macOS)."
