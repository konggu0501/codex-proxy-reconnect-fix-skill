#!/bin/zsh
set -u

PROXY_HOST="127.0.0.1"
PROXY_PORT=""
LAUNCHER_NAME="Codex-Proxy"
OUTPUT_DIR="$PWD"
PROXY_APP=""
LOG_FILE_NAME="Codex-Proxy-launcher.log"

usage() {
  cat <<'USAGE'
Usage: install-launcher.sh --proxy-port PORT [options]

Options:
  --proxy-host HOST       Local proxy host. Default: 127.0.0.1
  --proxy-port PORT       Local HTTP proxy port. Required.
  --launcher-name NAME    App name. Default: Codex-Proxy
  --output-dir DIR        Directory where NAME.app is created. Default: current directory
  --proxy-app PATH        Optional proxy app to open before Codex
  --log-file-name NAME    Log file in ~/Library/Logs. Default: Codex-Proxy-launcher.log
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --proxy-host)
      PROXY_HOST="${2:-}"; shift 2 ;;
    --proxy-port)
      PROXY_PORT="${2:-}"; shift 2 ;;
    --launcher-name)
      LAUNCHER_NAME="${2:-}"; shift 2 ;;
    --output-dir)
      OUTPUT_DIR="${2:-}"; shift 2 ;;
    --proxy-app)
      PROXY_APP="${2:-}"; shift 2 ;;
    --log-file-name)
      LOG_FILE_NAME="${2:-}"; shift 2 ;;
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

if [[ ! -d "$OUTPUT_DIR" ]]; then
  echo "ERROR: output dir does not exist: $OUTPUT_DIR" >&2
  exit 2
fi

APP_DIR="$OUTPUT_DIR/$LAUNCHER_NAME.app"
CONTENTS="$APP_DIR/Contents"
MACOS="$CONTENTS/MacOS"
RESOURCES="$CONTENTS/Resources"
BUNDLE_ID="local.codex.$(echo "$LAUNCHER_NAME" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9-' | sed 's/^-*//;s/-*$//')"
if [[ "$BUNDLE_ID" == "local.codex." ]]; then
  BUNDLE_ID="local.codex.proxy.launcher"
fi

if [[ -e "$APP_DIR" ]]; then
  BACKUP="$APP_DIR.backup.$(/bin/date +%Y%m%d%H%M%S)"
  /bin/mv "$APP_DIR" "$BACKUP"
  echo "Backed up existing launcher to: $BACKUP"
fi

/bin/mkdir -p "$MACOS" "$RESOURCES"

cat > "$CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDisplayName</key>
  <string>$LAUNCHER_NAME</string>
  <key>CFBundleExecutable</key>
  <string>codex-proxy-launcher-bin</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>$LAUNCHER_NAME</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>1.0</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>10.15</string>
</dict>
</plist>
PLIST

printf 'APPL????' > "$CONTENTS/PkgInfo"

cat > "$RESOURCES/codex-proxy-launcher.zsh" <<SCRIPT
#!/bin/zsh
set -u

LOG_FILE="\$HOME/Library/Logs/$LOG_FILE_NAME"
PROXY_HOST="$PROXY_HOST"
PROXY_PORT="$PROXY_PORT"
PROXY_URL="http://$PROXY_HOST:$PROXY_PORT"
CHATGPT_PROBE_URL="https://chatgpt.com/cdn-cgi/trace"
PROXY_APP="$PROXY_APP"

log() {
  /bin/mkdir -p "\$HOME/Library/Logs" >/dev/null 2>&1
  /bin/echo "\$(/bin/date '+%Y-%m-%d %H:%M:%S') \$*" >> "\$LOG_FILE"
}

if [[ -d "/Applications/ChatGPT.app" ]]; then
  APP_PATH="/Applications/ChatGPT.app"
  APP_EXECUTABLE="\$APP_PATH/Contents/MacOS/ChatGPT"
elif [[ -d "/Applications/Codex.app" ]]; then
  APP_PATH="/Applications/Codex.app"
  APP_EXECUTABLE="\$APP_PATH/Contents/MacOS/Codex"
else
  log "launch failed: no ChatGPT.app or Codex.app found"
  exit 1
fi

CODEX_CLI="\$APP_PATH/Contents/Resources/codex"

/usr/bin/osascript -e 'tell application id "com.openai.codex" to quit' >/dev/null 2>&1

for _ in {1..20}; do
  if ! /usr/bin/pgrep -x Codex >/dev/null 2>&1 && ! /usr/bin/pgrep -x ChatGPT >/dev/null 2>&1; then
    break
  fi
  /bin/sleep 0.25
done

/usr/bin/pkill -f '/Contents/Resources/codex app-server' >/dev/null 2>&1
/usr/bin/pkill -f '/.codex/packages/standalone/current/codex app-server' >/dev/null 2>&1
/usr/bin/pkill -f '/.codex/packages/standalone/current/bin/codex app-server' >/dev/null 2>&1
/usr/bin/pkill -f '/.codex/packages/standalone/releases/.*/bin/codex app-server' >/dev/null 2>&1

for _ in {1..20}; do
  /usr/bin/pgrep -f 'codex app-server' >/dev/null 2>&1 || break
  /bin/sleep 0.25
done

if [[ -n "\$PROXY_APP" && -d "\$PROXY_APP" ]]; then
  /usr/bin/open -ga "\$PROXY_APP" >/dev/null 2>&1
fi

log "starting launch sequence"

port_ready=0
for _ in {1..80}; do
  if /usr/bin/nc -z "\$PROXY_HOST" "\$PROXY_PORT" >/dev/null 2>&1; then
    port_ready=1
    break
  fi
  /bin/sleep 0.25
done

if [[ "\$port_ready" != "1" ]]; then
  log "proxy port \$PROXY_HOST:\$PROXY_PORT did not become ready before launch"
fi

export HTTP_PROXY="\$PROXY_URL"
export HTTPS_PROXY="\$PROXY_URL"
unset ALL_PROXY
unset all_proxy
export NO_PROXY="127.0.0.1,localhost,::1,*.local"
export PATH="\$HOME/.local/bin:\$PATH"
export CODEX_CLI_PATH="\$CODEX_CLI"

proxy_ready=0
for _ in {1..10}; do
  http_code=\$(/usr/bin/curl -sS -o /dev/null -w "%{http_code}" --connect-timeout 3 --max-time 8 --proxy "\$PROXY_URL" "\$CHATGPT_PROBE_URL" 2>/dev/null)
  if [[ "\$http_code" != "000" && -n "\$http_code" ]]; then
    proxy_ready=1
    log "proxy probe succeeded with HTTP \$http_code"
    break
  fi
  log "proxy probe failed with HTTP \${http_code:-none}; retrying"
  /bin/sleep 1
done

if [[ "\$proxy_ready" == "1" ]]; then
  /bin/sleep 2
else
  log "proxy probe did not succeed; launching Codex anyway"
fi

if [[ ! -x "\$APP_EXECUTABLE" || ! -x "\$CODEX_CLI_PATH" ]]; then
  log "launch failed: executable=\$APP_EXECUTABLE cli=\$CODEX_CLI_PATH"
  exit 1
fi

log "launching \$APP_EXECUTABLE with CODEX_CLI_PATH=\$CODEX_CLI_PATH"

exec "\$APP_EXECUTABLE" \\
  --proxy-server="\$PROXY_URL" \\
  --proxy-bypass-list="127.0.0.1;localhost;::1;*.local" \\
  "\$@"
SCRIPT

/bin/chmod 644 "$RESOURCES/codex-proxy-launcher.zsh"

cat > "$RESOURCES/codex-proxy-wrapper.c" <<'C'
#include <libgen.h>
#include <mach-o/dyld.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

int main(int argc, char *argv[]) {
  char executable_path[PATH_MAX];
  uint32_t executable_path_size = sizeof(executable_path);

  if (_NSGetExecutablePath(executable_path, &executable_path_size) != 0) {
    return 1;
  }

  char executable_dir_buffer[PATH_MAX];
  snprintf(executable_dir_buffer, sizeof(executable_dir_buffer), "%s", executable_path);
  char *executable_dir = dirname(executable_dir_buffer);

  char contents_dir_buffer[PATH_MAX];
  snprintf(contents_dir_buffer, sizeof(contents_dir_buffer), "%s", executable_dir);
  char *contents_dir = dirname(contents_dir_buffer);

  char script_path[PATH_MAX];
  snprintf(script_path, sizeof(script_path), "%s/Resources/codex-proxy-launcher.zsh", contents_dir);

  char **args = calloc((size_t)argc + 3, sizeof(char *));
  if (!args) {
    return 1;
  }

  args[0] = "/bin/zsh";
  args[1] = script_path;
  for (int i = 1; i < argc; i++) {
    args[i + 1] = argv[i];
  }
  args[argc + 1] = NULL;

  execv("/bin/zsh", args);
  perror("execv");
  return 1;
}
C

if command -v clang >/dev/null 2>&1; then
  clang "$RESOURCES/codex-proxy-wrapper.c" -o "$MACOS/codex-proxy-launcher-bin"
else
  echo "ERROR: clang is required to build the native launcher wrapper" >&2
  exit 1
fi

/bin/chmod +x "$MACOS/codex-proxy-launcher-bin"
/usr/bin/plutil -lint "$CONTENTS/Info.plist" >/dev/null

if command -v codesign >/dev/null 2>&1; then
  /usr/bin/codesign --force --sign - --deep "$APP_DIR" >/dev/null 2>&1 || true
fi

echo "Created launcher: $APP_DIR"
echo "Log file: ~/Library/Logs/$LOG_FILE_NAME"
echo "Proxy: http://$PROXY_HOST:$PROXY_PORT"
