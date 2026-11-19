#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source "../script/bootstrap.bash"

BASE_DIR="$HOME/.helper-scripts"
mkdir -p "$BASE_DIR" 2>&1 > /dev/null

COMMON_DIR="$BASE_DIR/common"
MAC_DIR="$BASE_DIR/macos"
LINUX_DIR="$BASE_DIR/linux"

[ -d "$COMMON_DIR" ] || ln -sf "$DOTFILES/helper-scripts/common/" "$COMMON_DIR"

if is_mac; then
  [ -d "$MAC_DIR" ] || ln -sf "$DOTFILES/helper-scripts/macos/" "$MAC_DIR"
elif [ -d "$DOTFILES/helper-scripts/linux" ]; then
  [ -d "$LINUX_DIR" ] || ln -sf "$DOTFILES/helper-scripts/linux/" "$LINUX_DIR"
elif [ -L "$LINUX_DIR" ] && [ "$(readlink "$LINUX_DIR")" = "$DOTFILES/helper-scripts/linux/" ]; then
  rm "$LINUX_DIR"
fi
