#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_disable

unlink_managed "$MODULE_DIR/config.symlink" "$HOME/.config/nvim"
uninstall_mise
printf 'Uninstall of %s complete. User data, backups, shared dependencies and system preferences were not intentionally removed.\n' "$module_name"
