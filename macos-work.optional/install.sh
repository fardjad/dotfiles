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
mise_install_module

python3 ./sync-secrets.py apply --optional

if check_command aws; then
  info "Updating AWS Agent Toolkit skills in ~/.agents/skills..."
  aws agent-toolkit update-skill --all --agent universal || info "Skipping AWS skill update (AWS credentials may be unavailable)."
fi
