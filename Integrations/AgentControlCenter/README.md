# XYZLCU Control Center (`v1.1.0`)

Menu-bar control center and Readiness Check app for **XYZLCU** (`com.xyztech.xyzlcu.agent.control`, macOS 13+ Universal `arm64` + `x86_64`).

## Features

- **Menu-Bar Control Center**: live session, target window, last action/result from `~/.xyzlcu/agent-control.json`; one-click **Allow next**, **Deny**, **Take over**, **Emergency stop**, **Resume**, speed profile switch (`normal` / `fast` / `turbo` / `instant` / `hyper`), **Guide** read-only toggle, session-scope & clipboard guards, takeover / loop-breaker reset, manual daemon restart, and live p50/p95 latency from `~/.xyzlcu/latency.jsonl`. Double-Esc also triggers emergency stop.
- **Redesigned First-Launch Readiness UI**: native macOS card layout checking System Permissions (Accessibility & Screen Recording), Runtime (signing identity & `xyzlcu-core` version), and MCP & Connections (stdio handshake across 3 protocol versions, read-only `focus_status`, and client registration):
  - One-click Accessibility & Screen Recording guidance with System Settings deep links and Finder reveal.
  - Automatic 1.5 s permission polling while waiting for grants, plus a one-click relaunch button after granting Screen Recording.
  - Inline **Resume** action when `focus_status` is in emergency-stop state.
  - One-click **Codex MCP registration** (with automatic config backup) and one-click JSON config copy.
- **12-Language Native Localization + RTL**: `en`, `zh-Hans`, `zh-Hant`, `ja`, `ko`, `de`, `fr`, `es`, `pt-BR`, `it`, `ru`, and `ar` (full right-to-left layout mirroring). Switch languages live from the menu bar (**Follow System** + all 12 native language names) with instant UI refresh and zero restart.

## Build & Install to `/Applications/XYZLCU.app` (Stable Local Signing)

`XYZLCU_AGENT_STABLE=1` uses `scripts/local-identity.sh` to create a self-signed certificate in a dedicated keychain so macOS TCC grants (Accessibility & Screen Recording) persist across rebuilds:

```sh
AGENT_STAGE="$(mktemp -d /tmp/xyzlcu-agent-XXXXXX)" && rm -rf "$AGENT_STAGE"
XYZLCU_AGENT_STABLE=1 ./build.sh "$AGENT_STAGE"
codesign --verify --deep --strict "$AGENT_STAGE/XYZLCU.app"
rm -rf "/Applications/XYZLCU.app"
ditto "$AGENT_STAGE/XYZLCU.app" "/Applications/XYZLCU.app"
rm -rf "/Applications/XYZLCU Agent.app"  # remove the legacy bundle name, if present
rm -rf "$AGENT_STAGE"
open "/Applications/XYZLCU.app"
```

Or pass an existing codesign identity:

```sh
XYZLCU_AGENT_SIGN_IDENTITY='<existing identity>' ./build.sh /absolute/new/agent-output
```

## Self-Test (Headless)

Verifies control admission, double-Esc halt, Guide refusal, readiness rows, and 100% key/format parity across all 12 `.lproj` bundles:

```sh
"/Applications/XYZLCU.app/Contents/MacOS/XYZLCUAgent" --selftest
```

This app does not open an unauthenticated network port, does not install a login item automatically, and never triggers system permission prompts without an explicit user click.
