#!/usr/bin/env bash
set -e

cd "$(dirname "$0")"
source ../script/bootstrap.bash
if [ "$#" -eq 0 ]; then
  repair=0
  module_enable
  bash "$DOTFILES/python/install.sh"
  bash "$DOTFILES/uv/install.sh"
elif [ "$#" -eq 1 ] && [ "$1" = --repair-environment ]; then
  repair=1
else
  fail 'unexpected manager installer arguments'
fi

case "${XDG_DATA_HOME:-}" in
  /*) data_home="$XDG_DATA_HOME" ;;
  *) data_home="$HOME/.local/share" ;;
esac
env_dir="$data_home/dotfiles/dotfiles-manager"
if [ "$repair" -eq 0 ]; then
  mkdir -p "$(dirname "$env_dir")"
fi
if [ -L "$env_dir" ] || { [ -e "$env_dir" ] && [ ! -d "$env_dir" ]; }; then
  fail "refusing unsafe manager environment: $env_dir"
fi
if [ -d "$env_dir" ]; then
  [ -f "$env_dir/.dotfiles-owned" ] && [ ! -L "$env_dir/.dotfiles-owned" ] \
    || fail "manager environment is not owned by this module: $env_dir"
elif [ "$repair" -eq 1 ]; then
  fail "manager environment is missing: $env_dir"
else
  mkdir "$env_dir"
  : > "$env_dir/.dotfiles-owned"
fi

# Never replace a user-owned selection or follow a link into another directory.
current_file="$env_dir/.dotfiles-current"
selected="$env_dir"
if [ -e "$current_file" ] || [ -L "$current_file" ]; then
  [ -f "$current_file" ] && [ ! -L "$current_file" ] \
    || fail "refusing unsafe manager environment selection: $current_file"
  current="$(cat "$current_file")"
  [[ "$current" =~ ^[.]venv-[a-zA-Z0-9]{6}$ ]] \
    || fail "refusing unmanaged manager environment selection: $current_file"
  selected="$env_dir/$current"
  if [ -L "$selected" ] || [ ! -d "$selected" ] \
    || [ ! -f "$selected/.dotfiles-owned" ] || [ -L "$selected/.dotfiles-owned" ]; then
    fail "refusing unsafe manager environment: $selected"
  fi
fi

python_bin="$(mise -C "$DOTFILES/python" which python3 --tool python)"
uv_bin="$(mise -C "$DOTFILES/uv" which uv --tool github:astral-sh/uv)"
[ -x "$python_bin" ] || fail 'mise did not provide a Python executable'
[ -x "$uv_bin" ] || fail 'mise did not provide a uv executable'

if [ "$repair" -eq 0 ] && [ -x "$selected/bin/python" ] \
  && selected_version="$(
    "$selected/bin/python" -I - "$selected" 2> /dev/null << 'PY'
import os
import platform
import sys
import sysconfig

root = os.path.realpath(sys.argv[1])
paths = (sysconfig.get_path(name) for name in ("purelib", "platlib", "scripts"))
if os.path.realpath(sys.prefix) != root or any(
    os.path.commonpath((root, os.path.realpath(path))) != root for path in paths
):
    raise SystemExit(1)
print(platform.python_version())
PY
  )"; then
  # Keep the existing interpreter and any extra user-installed packages. An
  # exact version request prevents uv from replacing a healthy environment.
  UV_PROJECT_ENVIRONMENT="$selected" "$uv_bin" sync --locked --no-install-project --inexact --python "$selected_version" --project "$MODULE_DIR"
else
  # A venv is not relocatable: create it at its final path, and only publish
  # the selection after dependency installation succeeds. Leave older
  # environments untouched, including any user files they contain.
  (
    new_env="$(mktemp -d "$env_dir/.venv-XXXXXX")"
    published=0
    trap 'if [ "$published" -eq 0 ]; then rm -rf -- "$new_env"; fi' EXIT
    "$uv_bin" venv --allow-existing --python "$python_bin" "$new_env"
    UV_PROJECT_ENVIRONMENT="$new_env" "$uv_bin" sync --locked --no-install-project --python "$python_bin" --project "$MODULE_DIR"
    : > "$new_env/.dotfiles-owned"
    printf '%s\n' "${new_env##*/}" > "$new_env/.dotfiles-current"
    # If publication fails, leave the completed environment rather than risk
    # deleting it after a successful rename interrupted by a signal.
    published=1
    mv -f -- "$new_env/.dotfiles-current" "$current_file"
  )
fi

if [ "$repair" -eq 0 ]; then
  mkdir -p "$HOME/.local/bin"
  link_file ./dotfiles-manager "$HOME/.local/bin/dotfiles-manager"
  user 'Run dotfiles-manager to manage modules. Its Python environment is separate from your projects.'
fi
