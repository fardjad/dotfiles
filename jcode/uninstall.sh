#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_disable

# Only remove a launcher whose binary matches this checkout's patched build.
# Leave all builds, source and installed assets intact.
launcher="${JCODE_INSTALL_DIR:-$HOME/.local/bin}/jcode"
build_bin="$HOME/.jcode/source/.patched-jcode/target/release/jcode"
if [ -L "$launcher" ] && [ -f "$launcher" ] && [ -f "$build_bin" ] && cmp -s "$build_bin" "$launcher"; then
  unlink_managed "$HOME/.jcode/builds/current/jcode" "$launcher"
fi
if [ -e "$launcher" ] || [ -L "$launcher" ]; then
  printf 'Preserving Jcode launcher with unverified ownership: %s\n' "$launcher" >&2
fi
if [ -d "$HOME/.jcode/source" ]; then
  printf 'Preserving Jcode source, builds and assets; check custom launcher locations manually.\n' >&2
fi
jcode_home="${JCODE_HOME:-$HOME/.jcode}"
unlink_managed "$HOME/.jcode/source/customizations/config.toml" "$jcode_home/config.toml"
unlink_managed "$MODULE_DIR/jcode.symlink/config.toml" "$HOME/.jcode/config.toml"
printf 'Uninstall of %s complete. User data, backups, shared dependencies and system preferences were not intentionally removed.\n' "$module_name"
