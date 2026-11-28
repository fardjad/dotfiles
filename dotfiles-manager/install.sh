#!/usr/bin/env bash
set -e

cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_enable

bash "$DOTFILES/python/install.sh"
bash "$DOTFILES/uv/install.sh"
python_bin="$(mise -C "$DOTFILES/python" which python3 --tool python)"
uv_bin="$(mise -C "$DOTFILES/uv" which uv --tool github:astral-sh/uv)"
[ -x "$python_bin" ] || fail 'mise did not provide a Python executable'
[ -x "$uv_bin" ] || fail 'mise did not provide a uv executable'

case "${XDG_DATA_HOME:-}" in
  /*) data_home="$XDG_DATA_HOME" ;;
  *) data_home="$HOME/.local/share" ;;
esac
env_dir="$data_home/dotfiles/dotfiles-manager"
mkdir -p "$(dirname "$env_dir")"
if [ -L "$env_dir" ] || { [ -e "$env_dir" ] && [ ! -d "$env_dir" ]; }; then
  fail "refusing unsafe manager environment: $env_dir"
fi
if [ -d "$env_dir" ]; then
  [ -f "$env_dir/.dotfiles-owned" ] && [ ! -L "$env_dir/.dotfiles-owned" ] ||
    fail "manager environment is not owned by this module: $env_dir"
else
  mkdir "$env_dir"
  : > "$env_dir/.dotfiles-owned"
fi
"$uv_bin" venv --allow-existing --python "$python_bin" "$env_dir"
UV_PROJECT_ENVIRONMENT="$env_dir" "$uv_bin" sync --locked --no-install-project --python "$python_bin" --project "$MODULE_DIR"

mkdir -p "$HOME/.local/bin"
link_file ./dotfiles-manager "$HOME/.local/bin/dotfiles-manager"
user 'Run dotfiles-manager to manage modules. Its Python environment is separate from your projects.'
