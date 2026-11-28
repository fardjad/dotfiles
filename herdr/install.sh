#!/usr/bin/env bash
set -e

cd "$(dirname "$0")"
source "../script/bootstrap.bash"
module_enable

if [ "${XDG_CONFIG_HOME+x}" = x ] && [ -z "$XDG_CONFIG_HOME" ]; then
  fail 'XDG_CONFIG_HOME must not be empty'
fi
if [ "${XDG_STATE_HOME+x}" = x ] && [ -z "$XDG_STATE_HOME" ]; then
  fail 'XDG_STATE_HOME must not be empty'
fi

config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/herdr"
mkdir -p "$config_dir"
link_file "herdr.symlink/config.toml" "$config_dir/config.toml"

bash ../python/install.sh
bash ../rust/install.sh
mise_install_module

# Resolve tools through their owning module configs even without shell activation.
herdr_bin="$(mise which herdr --tool herdr)"
python_bin="$(mise -C "$DOTFILES/python" which python3 --tool python)"
cargo_bin="$(mise -C "$DOTFILES/rust" which cargo --tool rust)"
[ -x "$herdr_bin" ] && [ -x "$python_bin" ] && [ -x "$cargo_bin" ] || fail 'mise did not provide Herdr, Python and Cargo executables'
PATH="$(dirname "$cargo_bin"):$PATH"
export PATH
HERDR_BIN="$herdr_bin" "$python_bin" ./install-plugins.py
