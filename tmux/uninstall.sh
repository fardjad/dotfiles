#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_disable

unlink_managed "$MODULE_DIR/tmux.symlink" "$HOME/.tmux"
unlink_managed "$MODULE_DIR/tmux.conf.symlink" "$HOME/.tmux.conf"
uninstall_brew
printf 'Uninstall of %s complete. User data, backups, shared dependencies and system preferences were not intentionally removed.\n' "$module_name"
