#!/usr/bin/env bash
set -e

cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_disable

unlink_managed "$MODULE_DIR/dotfiles-manager" "$HOME/.local/bin/dotfiles-manager"
case "${XDG_DATA_HOME:-}" in
  /*) data_home="$XDG_DATA_HOME" ;;
  *) data_home="$HOME/.local/share" ;;
esac
env_dir="$data_home/dotfiles/dotfiles-manager"
if [ -L "$env_dir" ] || { [ -e "$env_dir" ] && [ ! -d "$env_dir" ]; }; then
  printf 'Refusing unsafe manager environment: %s\n' "$env_dir" >&2
  exit 1
fi
if [ -d "$env_dir" ]; then
  if [ ! -f "$env_dir/.dotfiles-owned" ] || [ -L "$env_dir/.dotfiles-owned" ]; then
    printf 'Preserving unmanaged manager environment: %s\n' "$env_dir" >&2
    exit 1
  fi
  rm -rf -- "$env_dir"
  printf 'Removed manager environment: %s\n' "$env_dir"
fi
printf 'Manager logs and the shared Python and uv modules were left in place.\n'
