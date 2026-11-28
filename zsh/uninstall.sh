#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source ../script/bootstrap.bash
module_disable

if check_login_shell zsh; then
  :
else
  status=$?
  [ "$status" -eq 1 ] || fail 'Could not inspect the login shell; Zsh was not removed'
  system_shell=''
  for candidate in /bin/zsh /bin/bash; do
    [ -x "$candidate" ] || continue
    grep -F -x -q -- "$candidate" /etc/shells || continue
    resolved="$(readlink -f "$candidate")" || continue
    case "$resolved" in
      /bin/* | /usr/bin/*)
        system_shell="$candidate"
        break
        ;;
    esac
  done
  [ -n "$system_shell" ] || fail 'No usable system shell is listed in /etc/shells; Zsh was not removed'
  account="$(id -un)" || fail 'Could not determine the current account; Zsh was not removed'
  info "changing login shell to $system_shell"
  if is_mac; then
    chsh -u "$account" -s "$system_shell" || fail 'Could not change the login shell; Zsh was not removed'
  else
    sudo chsh "$account" -s "$system_shell" || fail 'Could not change the login shell; Zsh was not removed'
  fi
  current_shell="$(login_shell "$account")" || fail 'Could not verify the login shell; Zsh was not removed'
  [ "$current_shell" = "$system_shell" ] || fail 'Login shell did not change; Zsh was not removed'
fi

unlink_managed "$MODULE_DIR/zshrc.symlink" "$HOME/.zshrc"
unlink_managed "$MODULE_DIR/zsh_plugins.txt.symlink" "$HOME/.zsh_plugins.txt"
unlink_managed "$MODULE_DIR/fsh.symlink" "$HOME/.fsh"
uninstall_brew
printf 'Uninstall of %s complete. User data, backups, shared dependencies and system preferences were not intentionally removed.\n' "$module_name"
