#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source "../script/bootstrap.bash"
module_enable
# Install this module's Brewfile without forwarding installer arguments.
# shellcheck disable=SC2119
brew_bundle_install
mise_install_module
