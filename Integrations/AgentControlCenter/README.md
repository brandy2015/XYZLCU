# XYZLCU Control Center

Menu-bar control center and Readiness Check app for **XYZLCU** (`com.xyztech.xyzlcu.agent.control`, macOS 13+ Universal `arm64` + `x86_64`).

## Open Codex tasks in XYZLCU

Current main uses `2.0.0-dev.2026122901`, build 50. [Merge checks](../../docs/validation/MAIN_MERGE_20261229.md).

The earlier [review branch](../../docs/validation/PEER_UPDATES_20261229.md#build) identifies its app as `2.0.0-dev.20261229`, build 48, with a helper of the same version. Review testing leaves login settings unchanged. Use the links below only for the published candidate.

[Pre-release v2.0.0-rc.3](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.3) combines the task panel and the control center under the same app name and identifier. Open **XYZLCU.app** to write with Codex. Choose **Codex Tasks** in its menu to return, or **One phrase with floating progress** for a single eligible blank task. The task summary and **Stop current task** appear in the main menu. Open **Task Settings** for opt-in shortcuts, automatic progress, longer button previews and permission status.

The [universal archive](https://github.com/brandy2015/XYZLCU/releases/download/v2.0.0-rc.3/xyzlcu-v2.0.0-rc.3-macos-universal.zip) contains a single **XYZLCU.app** with a task helper matching the included `xyzlcu-core`. Install the CLI and MCP pair only if needed. For local builds, [scripts/build_xyzlcu.sh](../../scripts/build_xyzlcu.sh) outputs an app-only ZIP. Both routes sign the same bundle identity. [Validation](../../docs/validation/XYZLCU_UNIFIED_20261227.md) · [Migration](../../docs/release-notes/v2.0.0-rc.3.md).

## Features

- **Launch at Login** (RC3 pre-release). Open the XYZLCU menu and check or uncheck this item. Only an explicit request changes registration. Approval and unavailable states offer the Login Items pane. In the latter case add or remove XYZLCU under **Open at Login**. A recognized login launch keeps the panel and onboarding closed. Daemon keepalive remains a separate preference. [Implementation and checks](../../docs/validation/LOGIN_ITEM_20261228.md)

- **Menu-Bar Control Center**: live session, target window, last action/result from `~/.xyzlcu/agent-control.json`; one-click **Allow next**, **Deny**, **Take over**, **Emergency stop**, **Resume**, speed profile switch (`normal` / `fast` / `turbo` / `instant` / `hyper`), **Guide** read-only toggle, session-scope & clipboard guards, takeover / loop-breaker reset, manual daemon restart, and live p50/p95 latency from `~/.xyzlcu/latency.jsonl`. Double-Esc also triggers emergency stop.
- **Redesigned First-Launch Readiness UI**: native macOS card layout checking System Permissions (Accessibility & Screen Recording), Runtime (signing identity & `xyzlcu-core` version), and MCP & Connections (stdio handshake across 3 protocol versions, read-only `focus_status`, and client registration):
  - One-click Accessibility & Screen Recording guidance with System Settings deep links and Finder reveal.
  - Automatic 1.5 s permission polling while waiting for grants, plus a one-click relaunch button after granting Screen Recording.
  - Inline **Resume** action when `focus_status` is in emergency-stop state.
  - One-click **Codex MCP registration** (with automatic config backup) and one-click JSON config copy.
  - The [development branch](../../docs/validation/PEER_UPDATES_20261229.md#registration) checks the displayed command, serializes confirmed app writes and verifies config and backup bytes. Keep any uncertain result for local review. Use `python3 -B scripts/test_codex_registration.py --core build/xyzlcu-core` from the repository root to test with disposable homes.
- **12-Language Native Localization + RTL**: `en`, `zh-Hans`, `zh-Hant`, `ja`, `ko`, `de`, `fr`, `es`, `pt-BR`, `it`, `ru`, and `ar` (full right-to-left layout mirroring). Switch languages live from the menu bar (**Follow System** + all 12 native language names) with instant UI refresh and zero restart.

## Build the menu app with the installed command pair

For a separate CLI and core installation, run the following from this directory with the matching command pair already installed. The optional `XYZLCU_AGENT_STABLE=1` path can create a self-signed identity in a dedicated keychain. Use it only if you have chosen local signing. A change of signing identity can affect permission grants.

```sh
AGENT_STAGE="$(mktemp -d /tmp/xyzlcu-agent-XXXXXX)"
XYZLCU_AGENT_STABLE=1 ./build.sh "$AGENT_STAGE/build.noindex"
codesign --verify --deep --strict "$AGENT_STAGE/build.noindex/XYZLCU.app"
```

An existing signing identity can be selected instead.

```sh
XYZLCU_AGENT_SIGN_IDENTITY='<existing identity>' ./build.sh /absolute/new/agent-output.noindex
```

Save drafts and quit before changing versions. Back up the current app in a ZIP, verify that it extracts correctly and keep a single installed copy in Applications. Neither build command installs the app.

## Self-test

The login control is disabled during both bundled self-tests. `--selftest-unified` reports a read-only `loginItemStatus` from this exact bundle. A result of `notFound` leaves the registration unknown. Run `bash scripts/test-codex-exit.sh` from the repository root for offline login-event and registration fixtures.

Verifies control admission, double-Esc halt, Guide refusal, readiness rows, and 100% key/format parity across all 12 `.lproj` bundles:

```sh
"/Applications/XYZLCU.app/Contents/MacOS/XYZLCUAgent" --selftest
```

Use `--selftest-unified` for the AppKit launch check in a GUI session. It exercises the shared menu, panel, settings and passive reopen with ordinary service startup isolated. It sends no Codex request. The explicit `--selftest-codex-panel-phrase` performs one signed-in synthetic Practice request and may use quota.

This app does not open an unauthenticated network port, does not install a login item automatically, and never triggers system permission prompts without an explicit user click.
