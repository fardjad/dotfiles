#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source "../script/bootstrap.bash"
module_enable
mise_install_module

if ! check_command python && ! check_command python3; then
  user 'make sure python is installed before running nvim'
fi

user 'you can optionally install gdu (https://github.com/dundee/gdu) for disk usage toggle terminal'

user "it's recommended to install one of the patched fonts available at https://www.nerdfonts.com/font-downloads"

NVIM_CONFIG="$HOME/.config/nvim"
if [ -e "$NVIM_CONFIG" ] || [ -L "$NVIM_CONFIG" ]; then
  user "$NVIM_CONFIG already exists, skipping"
  exit 0
fi

mkdir -p "$HOME/.config"
link_file "./config.symlink" "$NVIM_CONFIG"
