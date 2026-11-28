#!/usr/bin/env bash
set -euo pipefail

DOTFILES="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)"
umask 077
log_dir="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles"
mkdir -p "$log_dir"
log="$(mktemp "$log_dir/vm-test-setup.XXXXXX.log")"
printf 'Running %s/script/setup; full log: %s\n' "$DOTFILES" "$log"

if bash "$DOTFILES/script/setup" 2>&1 | tee "$log"; then
  :
else
  statuses=("${PIPESTATUS[@]}")
  printf 'Setup or logging failed; full setup log is retained at %s\n' "$log" >&2
  if [ "${statuses[0]}" -ne 0 ]; then
    exit "${statuses[0]}"
  fi
  exit "${statuses[1]}"
fi

# The installed Docker CLI and plugins must communicate with the actual engine.
mise exec -- docker version
mise exec -- docker info
mise exec -- docker compose version
mise exec -- docker buildx version
mise exec -- docker run --rm docker.io/library/alpine:3 /bin/true

# Start with a clean environment to exercise system login profiles as well as
# the installed interactive Zsh configuration and mise-managed tools.
zsh_bin="$(brew --prefix)/bin/zsh"
user="$(id -un)"
# The script is evaluated by the clean child zsh, not by this shell.
# shellcheck disable=SC2016
env -i HOME="$HOME" USER="$user" LOGNAME="$user" TERM=dumb PATH=/usr/bin:/bin \
  "$zsh_bin" -lic '
    set -e
    [[ $- == *i* ]]
    [[ "$DOTFILES" == "$0" ]]
    command -v brew
    command -v mise
    node --version
    rg --version
    docker info > /dev/null
  ' "$DOTFILES"

printf 'Guest installer and interactive-shell smoke tests passed. Setup log: %s\n' "$log"
