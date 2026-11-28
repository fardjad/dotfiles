#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_disable

if is_mac; then
  config_dir="$HOME/Library/Application Support/com.mitchellh.ghostty"
else
  config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/ghostty"
fi
unlink_managed "$MODULE_DIR/ghostty.symlink/config.ghostty" "$config_dir/config.ghostty"
printf 'Uninstall of %s complete. User data, backups, shared dependencies and system preferences were not intentionally removed.\n' "$module_name"
