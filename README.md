# Codex Proxy Reconnect Fix Skill

This repository contains a Codex skill for diagnosing and repairing Codex Desktop reconnecting problems on macOS when using a local proxy.

## Install

Place the `codex-proxy-reconnect-fix` folder into:

```bash
~/.codex/skills/
```

Then restart Codex or open a new task.

## Install With Codex

Ask Codex:

```text
Install the Codex skill from this GitHub repository path: <REPO_URL>/tree/main/codex-proxy-reconnect-fix
```

After installation, use:

```text
Use $codex-proxy-reconnect-fix to diagnose and repair Codex Desktop Reconnecting issues with my local proxy. Only Codex should use the proxy; do not enable global system proxy.
```

## What It Does

- Finds the current Codex/ChatGPT Desktop app path.
- Checks the embedded Codex CLI version.
- Checks the local proxy port.
- Tests ChatGPT reachability through the proxy.
- Creates a dedicated macOS launcher that only proxies Codex.
- Validates recent Codex WebSocket logs.
