#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_disable

unlink_managed "$MODULE_DIR/zshrc.symlink" "$HOME/.zshrc"
unlink_managed "$MODULE_DIR/zsh_plugins.txt.symlink" "$HOME/.zsh_plugins.txt"
unlink_managed "$MODULE_DIR/fsh.symlink" "$HOME/.fsh"
uninstall_brew
printf 'Uninstall of %s complete. User data, backups, shared dependencies and system preferences were not intentionally removed.\n' "$module_name"
