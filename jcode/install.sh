#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source "../script/bootstrap.bash"
module_enable

readonly JCODE_REPOSITORY='https://github.com/fardjad/jcode.git'
readonly JCODE_BRANCH='personalized'
readonly JCODE_SOURCE_DIR="$HOME/.jcode/source"

mkdir -p "$HOME/.jcode"
link_file "./jcode.symlink/config.toml" "$HOME/.jcode/config.toml"

if check_command jcode && [ "${JCODE_FORCE_INSTALL:-0}" != "1" ]; then
  info 'Jcode is already installed; skipping installation (set JCODE_FORCE_INSTALL=1 to override)'
  exit 0
fi

if [ "${JCODE_FORCE_INSTALL:-0}" = "1" ]; then
  info 'forcing Jcode source installation'
fi

bash "$DOTFILES/python/install.sh"
bash "$DOTFILES/bun/install.sh"
python_bin="$(mise -C "$DOTFILES/python" which python3 --tool python)"
[ -x "$python_bin" ] || fail 'mise did not provide Python'
bun_bin="$(mise -C "$DOTFILES/bun" which bun --tool bun)"
[ -x "$bun_bin" ] || fail 'mise did not provide Bun'

"$DOTFILES/just/install.sh"
"$DOTFILES/rust/install.sh"
just_bin="$(mise -C "$DOTFILES/just" which just --tool just)"
[ -x "$just_bin" ] || fail 'mise did not provide just'
cargo_bin="$(mise -C "$DOTFILES/rust" which cargo --tool rust)"
[ -x "$cargo_bin" ] || fail 'mise did not provide Cargo'
python_dir="$(dirname "$python_bin")"
bun_dir="$(dirname "$bun_bin")"
just_dir="$(dirname "$just_bin")"
cargo_dir="$(dirname "$cargo_bin")"
PATH="$python_dir:$bun_dir:$just_dir:$cargo_dir:$PATH"
export PATH

if [ -d "$JCODE_SOURCE_DIR/.git" ]; then
  if [ -n "$(git -C "$JCODE_SOURCE_DIR" status --porcelain)" ]; then
    fail "Jcode source is dirty: $JCODE_SOURCE_DIR"
  fi
  if [ "$(git -C "$JCODE_SOURCE_DIR" branch --show-current)" != "$JCODE_BRANCH" ]; then
    fail "Jcode source must be checked out on branch $JCODE_BRANCH: $JCODE_SOURCE_DIR"
  fi
elif [ -e "$JCODE_SOURCE_DIR" ]; then
  fail "$JCODE_SOURCE_DIR exists but is not a git repository"
else
  info 'cloning Jcode source'
  git clone --branch "$JCODE_BRANCH" "$JCODE_REPOSITORY" "$JCODE_SOURCE_DIR"
fi

(
  cd "$JCODE_SOURCE_DIR"
  just install-patched-version
  "$bun_bin" tools/scripts/setup_assets.ts
)
