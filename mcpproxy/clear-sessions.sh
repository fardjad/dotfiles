#!/usr/bin/env bash
# Clear historical MCPProxy sessions, activity records, and stale client presence
# from ~/.mcpproxy/config.db without touching OAuth tokens, tool approvals, profiles,
# or active client credentials.

set -e

DB_PATH="${1:-$HOME/.mcpproxy/config.db}"
if [[ ! -f "$DB_PATH" ]]; then
  echo "Database not found: $DB_PATH" >&2
  exit 1
fi

if ! command -v go >/dev/null 2>&1; then
  echo "go is required to edit BoltDB ($DB_PATH)" >&2
  exit 1
fi

SERVICE_KIND=""
PLIST="$HOME/Library/LaunchAgents/com.mcpproxy.serve.plist"
GUI_DOMAIN="gui/$(id -u)"

if [[ "$(uname -s)" == "Darwin" && -f "$PLIST" ]]; then
  SERVICE_KIND="launchd"
  /bin/launchctl bootout "$GUI_DOMAIN" "$PLIST" 2>/dev/null || true
  sleep 1
elif command -v systemctl >/dev/null 2>&1 && systemctl --user is-active --quiet mcpproxy.service 2>/dev/null; then
  SERVICE_KIND="systemd"
  systemctl --user stop mcpproxy.service
  sleep 1
fi

restart_service() {
  if [[ "$SERVICE_KIND" == "launchd" ]]; then
    /bin/launchctl bootstrap "$GUI_DOMAIN" "$PLIST"
  elif [[ "$SERVICE_KIND" == "systemd" ]]; then
    systemctl --user start mcpproxy.service
  fi
}

WORK="$(mktemp -d)"
cleanup() {
  rm -rf "$WORK"
  restart_service
}
trap cleanup EXIT

mkdir -p "$WORK/app"
cat > "$WORK/app/main.go" <<'EOF'
package main

import (
	"encoding/json"
	"fmt"
	"log"
	"os"

	bolt "go.etcd.io/bbolt"
)

func main() {
	db, err := bolt.Open(os.Args[1], 0600, nil)
	if err != nil {
		log.Fatal(err)
	}
	defer db.Close()

	buckets := []string{
		"mcp_sessions",
		"work_sessions",
		"work_session_rows",
		"work_session_mirror_links",
		"activity_records",
		"activity_stats",
	}

	err = db.Update(func(tx *bolt.Tx) error {
		for _, name := range buckets {
			if tx.Bucket([]byte(name)) != nil {
				if err := tx.DeleteBucket([]byte(name)); err != nil {
					return err
				}
				if _, err := tx.CreateBucket([]byte(name)); err != nil {
					return err
				}
				fmt.Println("cleared bucket:", name)
			}
		}

		if b := tx.Bucket([]byte("activation")); b != nil {
			_ = b.Delete([]byte("mcp_clients_seen_ever"))
		}

		if b := tx.Bucket([]byte("onboarding")); b != nil {
			if raw := b.Get([]byte("wizard_state")); raw != nil {
				var state map[string]any
				if err := json.Unmarshal(raw, &state); err == nil {
					state["client_last_seen"] = map[string]any{}
					if updated, err := json.Marshal(state); err == nil {
						if err := b.Put([]byte("wizard_state"), updated); err != nil {
							return err
						}
						fmt.Println("cleared onboarding/wizard_state.client_last_seen")
					}
				}
			}
		}
		return nil
	})
	if err != nil {
		log.Fatal(err)
	}
}
EOF

(
  cd "$WORK/app"
  go mod init clear-sessions >/dev/null 2>&1
  go get go.etcd.io/bbolt >/dev/null 2>&1
  go run main.go "$DB_PATH"
)
