export MCPPROXY_TELEMETRY=false

# Switch one or all MCPProxy clients between profiles (default: readonly / full) without reconnecting.
# Usage:
#   mcp-mode readonly          # switch all bound clients to readonly
#   mcp-mode full              # switch all bound clients to full
#   mcp-mode full omp          # switch only omp to full
#   mcp-mode reset [client]    # revoke credentials and reconnect all (or one) harness
#   mcp-mode clear-sessions    # clear session/activity history and stale client rows in config.db
#   mcp-mode status            # show current client bindings
mcp-mode() {
  local mode="${1:-status}"
  local client="${2:-}"
  local module_dir="${ZSH:-$HOME/.dotfiles}/mcpproxy"
  local register_script="$module_dir/register-clients.py"

  case "$mode" in
    status)
      mcpproxy client list
      ;;
    reset)
      if [[ -n "$client" ]]; then
        python3 "$register_script" --reset --client "$client"
      else
        python3 "$register_script" --reset
      fi
      ;;
    clear-sessions)
      "$module_dir/clear-sessions.sh"
      ;;
    readonly|full|all)
      if [[ -n "$client" ]]; then
        mcpproxy client set-profile "$client" "$mode" --lock
      else
        local other="readonly"
        [[ "$mode" == "readonly" ]] && other="full"
        mcpproxy client set-profile --from-profile "$other" --to-profile "$mode"
        mcpproxy client set-profile --from-profile all --to-profile "$mode" 2>/dev/null || true
      fi
      ;;
    *)
      echo "Usage: mcp-mode <readonly|full|reset|clear-sessions|status> [client]" >&2
      return 1
      ;;
  esac
}
