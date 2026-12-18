#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source "../script/bootstrap.bash"
module_disable

if is_mac; then
  PLIST_PATH="$HOME/Library/LaunchAgents/com.mcpproxy.serve.plist"
  if [ -f "$PLIST_PATH" ]; then
    launchctl bootout "gui/$(id -u)" "$PLIST_PATH" 2>/dev/null || true
    rm -f "$PLIST_PATH"
    info "Removed LaunchAgent com.mcpproxy.serve"
  fi
elif check_command systemctl && systemctl --user status >/dev/null 2>&1; then
  UNIT_PATH="$HOME/.config/systemd/user/mcpproxy.service"
  if [ -f "$UNIT_PATH" ]; then
    systemctl --user disable --now mcpproxy.service 2>/dev/null || true
    rm -f "$UNIT_PATH"
    systemctl --user daemon-reload
    info "Removed systemd user service mcpproxy.service"
  fi
fi

python3 ./register-clients.py --remove
uninstall_mise
printf 'Uninstall of %s complete. User config (%s) was not removed.\n' "$module_name" "$HOME/.mcpproxy/mcp_config.json"
