#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source "../script/bootstrap.bash"
module_enable

if ! is_mac; then
  info "This machine is not running macOS. Skipping..."
  exit 0
fi

brew_bundle_install
