---
name: codex-proxy-reconnect-fix
description: Diagnose and repair Codex Desktop on macOS when it repeatedly shows Reconnecting, fails WebSocket connections, falls back to HTTP, or gets Connection refused while the user uses a local proxy and wants only Codex to use the proxy without enabling system-wide global proxy. Use for Codex/ChatGPT Desktop proxy launcher creation, repair, validation, and post-upgrade path fixes.
---

# Codex Proxy Reconnect Fix

## Goal

Restore stable Codex Desktop connectivity on macOS by launching only Codex through a local proxy. Do not enable or modify the macOS global system proxy unless the user explicitly asks.

The target network path is:

```text
Codex Desktop -> Codex app-server -> local proxy -> chatgpt.com WebSocket
```

Web browsing success is not sufficient. Treat WebSocket success in Codex logs as the primary confirmation.

## Workflow

1. Identify the installed app and CLI.
   - Prefer `/Applications/ChatGPT.app`.
   - Fall back to `/Applications/Codex.app`.
   - The embedded CLI is usually `Contents/Resources/codex`.
   - Confirm with `codex --version` and the app bundle `CFBundleShortVersionString`.

2. Identify the local proxy.
   - Ask the user for the HTTP proxy host and port if unknown.
   - If the user names a proxy app, inspect its local config when available.
   - Do not assume common ports.
   - Prefer HTTP proxy for `HTTP_PROXY` and `HTTPS_PROXY`; use SOCKS only when HTTP is unavailable and the client supports it.

3. Diagnose before editing.
   - Run `scripts/diagnose.sh --proxy-host HOST --proxy-port PORT`.
   - Network checks require approval because sandboxed network access is restricted.
   - Expected raw `curl -I` behavior against `https://chatgpt.com/backend-api/` is often `HTTP/1.1 200 Connection Established` followed by Cloudflare `HTTP/2 403`; this still proves the proxy can reach ChatGPT.

4. Create or repair a dedicated launcher.
   - Run `scripts/install-launcher.sh` with explicit proxy host, port, launcher name, and optional proxy app path.
   - The launcher must:
     - start the proxy app when provided,
     - wait for the local proxy port,
     - probe `https://chatgpt.com/cdn-cgi/trace` through the proxy,
     - export `HTTP_PROXY`, `HTTPS_PROXY`, and `NO_PROXY`,
     - set `CODEX_CLI_PATH` to the embedded CLI,
     - launch `/Applications/ChatGPT.app/Contents/MacOS/ChatGPT` or old `/Applications/Codex.app/Contents/MacOS/Codex`.

5. Validate after launch.
   - Inspect the launcher log.
   - Inspect `~/.codex/logs_2.sqlite` for the last 15-30 minutes.
   - Success indicators:
     - `successfully connected to websocket`,
     - launcher log says proxy probe succeeded,
     - no new `Connection refused`,
     - no repeated `stream disconnected`,
     - no persistent `falling back to HTTP`.
   - Harmless log lines can include unhandled response event traces and unrelated plugin warnings.

## Scripts

Use these scripts from the skill directory:

```bash
scripts/diagnose.sh --proxy-host 127.0.0.1 --proxy-port 59527
scripts/install-launcher.sh --proxy-host 127.0.0.1 --proxy-port 59527 --launcher-name "Codex-Proxy" --proxy-app "/Applications/Proxy.app"
```

Options:

- `--proxy-host`: local proxy host, usually `127.0.0.1`.
- `--proxy-port`: local HTTP proxy port.
- `--launcher-name`: launcher app name. Default: `Codex-Proxy`.
- `--output-dir`: where to create the `.app`. Default: current directory.
- `--proxy-app`: optional proxy application path to open before Codex.

## Decision Rules

- If the launcher points to `/Applications/Codex.app` but only `/Applications/ChatGPT.app` exists, repair the launcher.
- If the proxy port is closed, fix or start the proxy app before changing Codex.
- If the proxy port is open but ChatGPT cannot be reached through it, the proxy node or proxy rule is the likely cause.
- If HTTPS works but WebSocket times out, choose a proxy node that reliably supports WebSocket traffic.
- If Codex was just upgraded, re-check app path, embedded CLI path, and launcher log before changing proxy settings.
