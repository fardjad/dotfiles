#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_disable

uninstall_mise
unlink_managed "$MODULE_DIR/herdr.symlink/config.toml" "${XDG_CONFIG_HOME:-$HOME/.config}/herdr/config.toml"
printf 'Uninstall of %s complete. User data, backups, shared dependencies and system preferences were not intentionally removed.\n' "$module_name"
