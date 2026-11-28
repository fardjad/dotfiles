#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_disable

unlink_managed "$MODULE_DIR/linux" "$HOME/.helper-scripts/linux"
unlink_managed "$MODULE_DIR/macos" "$HOME/.helper-scripts/macos"
unlink_managed "$MODULE_DIR/common" "$HOME/.helper-scripts/common"
printf 'Uninstall of %s complete. User data, backups, shared dependencies and system preferences were not intentionally removed.\n' "$module_name"
