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

user "run $DOTFILES/macos/setup-macos.sh to setup macOS"
user "run 'brew autoupdate start 43200 --upgrade --cleanup --immediate --sudo' to enable auto update for brew"
