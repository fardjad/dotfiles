#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source "../script/bootstrap.bash"

if ! is_mac; then
  info "This machine is not running macOS. Skipping..."
  exit 0
fi
module_enable

# Install this module's Brewfile without forwarding installer arguments.
# shellcheck disable=SC2119
brew_bundle_install
