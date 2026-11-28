#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source "../script/bootstrap.bash"
module_enable
("$DOTFILES/rust/install.sh")
mise_install_module
