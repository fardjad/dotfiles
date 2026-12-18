#!/usr/bin/env bash

set -e

cd "$(dirname "$0")"
source "../script/bootstrap.bash"
module_enable

mise_install_module

python3 ./upsert-server.py --init
python3 ./upsert-server.py --file ./servers.json

MISE_SHIMS_DIR="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/shims"
MCPPROXY_BIN="$MISE_SHIMS_DIR/mcpproxy"

if is_mac; then
  PLIST_DIR="$HOME/Library/LaunchAgents"
  PLIST_PATH="$PLIST_DIR/com.mcpproxy.serve.plist"
  LOG_DIR="$HOME/.mcpproxy"
  mkdir -p "$PLIST_DIR" "$LOG_DIR"

  cat > "$PLIST_PATH" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.mcpproxy.serve</string>
  <key>ProgramArguments</key>
  <array>
    <string>${MCPPROXY_BIN}</string>
    <string>serve</string>
  </array>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key>
    <string>${MISE_SHIMS_DIR}:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
    <key>MCPPROXY_TELEMETRY</key>
    <string>false</string>
  </dict>
  <key>RunAtLoad</key>
  <true/>
  <key>KeepAlive</key>
  <true/>
  <key>StandardOutPath</key>
  <string>${LOG_DIR}/launchd.stdout.log</string>
  <key>StandardErrorPath</key>
  <string>${LOG_DIR}/launchd.stderr.log</string>
</dict>
</plist>
EOF

  GUI_DOMAIN="gui/$(id -u)"
  launchctl bootout "$GUI_DOMAIN" "$PLIST_PATH" 2>/dev/null || true
  launchctl bootstrap "$GUI_DOMAIN" "$PLIST_PATH"
  info "Started LaunchAgent com.mcpproxy.serve"
elif check_command systemctl && systemctl --user status >/dev/null 2>&1; then
  UNIT_DIR="$HOME/.config/systemd/user"
  UNIT_PATH="$UNIT_DIR/mcpproxy.service"
  mkdir -p "$UNIT_DIR"

  cat > "$UNIT_PATH" <<EOF
[Unit]
Description=MCPProxy server
After=network.target

[Service]
ExecStart=${MCPPROXY_BIN} serve
Environment=PATH=${MISE_SHIMS_DIR}:/home/linuxbrew/.linuxbrew/bin:/usr/local/bin:/usr/bin:/bin
Environment=MCPPROXY_TELEMETRY=false
Restart=on-failure
RestartSec=3

[Install]
WantedBy=default.target
EOF

  systemctl --user daemon-reload
  systemctl --user enable --now mcpproxy.service
  info "Started systemd user service mcpproxy.service"
fi

python3 ./sync-profiles.py
python3 ./register-clients.py
