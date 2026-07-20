#!/bin/zsh
set -u

PROXY_HOST="127.0.0.1"
PROXY_PORT=""
MINUTES="20"

usage() {
  cat <<'USAGE'
Usage: diagnose.sh --proxy-port PORT [--proxy-host HOST] [--minutes N]

Checks Codex Desktop app paths, versions, local proxy reachability, ChatGPT reachability
through the proxy, launcher logs, and recent Codex WebSocket-related logs.
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --proxy-host)
      PROXY_HOST="${2:-}"; shift 2 ;;
    --proxy-port)
      PROXY_PORT="${2:-}"; shift 2 ;;
    --minutes)
      MINUTES="${2:-}"; shift 2 ;;
    -h|--help)
      usage; exit 0 ;;
    *)
      echo "Unknown argument: $1" >&2; usage; exit 2 ;;
  esac
done

if [[ -z "$PROXY_PORT" ]]; then
  echo "ERROR: --proxy-port is required" >&2
  exit 2
fi

print_section() {
  echo
  echo "== $1 =="
}

find_app() {
  if [[ -d "/Applications/ChatGPT.app" ]]; then
    echo "/Applications/ChatGPT.app"
  elif [[ -d "/Applications/Codex.app" ]]; then
    echo "/Applications/Codex.app"
  else
    echo ""
  fi
}

APP_PATH="$(find_app)"

print_section "Codex app"
if [[ -n "$APP_PATH" ]]; then
  echo "app_path=$APP_PATH"
  /usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP_PATH/Contents/Info.plist" 2>/dev/null | sed 's/^/bundle_id=/'
  /usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Contents/Info.plist" 2>/dev/null | sed 's/^/desktop_version=/'
  /usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP_PATH/Contents/Info.plist" 2>/dev/null | sed 's/^/desktop_build=/'
else
  echo "ERROR: no /Applications/ChatGPT.app or /Applications/Codex.app found"
fi

print_section "Codex CLI"
if command -v codex >/dev/null 2>&1; then
  echo "path=$(command -v codex)"
  codex --version 2>&1
else
  echo "codex not found on PATH"
fi

if [[ -n "$APP_PATH" && -x "$APP_PATH/Contents/Resources/codex" ]]; then
  echo "embedded_cli=$APP_PATH/Contents/Resources/codex"
  "$APP_PATH/Contents/Resources/codex" --version 2>&1
fi

print_section "Proxy port"
if /usr/bin/nc -z "$PROXY_HOST" "$PROXY_PORT" >/dev/null 2>&1; then
  echo "proxy_port=ok $PROXY_HOST:$PROXY_PORT"
else
  echo "proxy_port=failed $PROXY_HOST:$PROXY_PORT"
fi

print_section "ChatGPT through proxy"
PROXY_URL="http://$PROXY_HOST:$PROXY_PORT"
/usr/bin/curl -I --max-time 20 -x "$PROXY_URL" https://chatgpt.com/backend-api/ 2>&1 | sed -n '1,40p'

print_section "Launcher log"
if [[ -f "$HOME/Library/Logs/Codex-Zongyunti-launcher.log" ]]; then
  tail -n 20 "$HOME/Library/Logs/Codex-Zongyunti-launcher.log"
else
  echo "no Codex-Zongyunti launcher log found"
fi

print_section "Recent Codex WebSocket summary"
DB="$HOME/.codex/logs_2.sqlite"
if [[ -f "$DB" ]]; then
  BASE_FILTER="ts > strftime('%s','now','-$MINUTES minutes') and coalesce(feedback_log_body,'') not like '%TRANSCRIPT%' and coalesce(feedback_log_body,'') not like '%tool exec_command%' and coalesce(feedback_log_body,'') not like '%tool apply_patch%'"
  sqlite3 "$DB" "select 'successfully_connected_websocket=' || count(*) from logs where $BASE_FILTER and feedback_log_body like '%successfully connected to websocket%';" 2>/dev/null
  sqlite3 "$DB" "select 'failed_to_connect_websocket=' || count(*) from logs where $BASE_FILTER and feedback_log_body like '%failed to connect%websocket%';" 2>/dev/null
  sqlite3 "$DB" "select 'connection_refused=' || count(*) from logs where $BASE_FILTER and feedback_log_body like '%Connection refused%';" 2>/dev/null
  sqlite3 "$DB" "select 'stream_disconnected=' || count(*) from logs where $BASE_FILTER and feedback_log_body like '%stream disconnected%';" 2>/dev/null
  sqlite3 "$DB" "select 'falling_back_to_http=' || count(*) from logs where $BASE_FILTER and feedback_log_body like '%falling back to HTTP%';" 2>/dev/null

  print_section "Recent important Codex log lines"
  sqlite3 "$DB" "select datetime(ts,'unixepoch','localtime'), level, substr(coalesce(feedback_log_body,''),1,700) from logs where $BASE_FILTER and (feedback_log_body like '%successfully connected to websocket%' or feedback_log_body like '%failed to connect%websocket%' or feedback_log_body like '%Connection refused%' or feedback_log_body like '%stream disconnected%' or feedback_log_body like '%falling back to HTTP%') order by ts desc, ts_nanos desc limit 12;" 2>/dev/null
else
  echo "no Codex logs database found at $DB"
fi
