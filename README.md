<div align="center">

# XYZLCU

**Fast, background-first macOS Local Computer Use (CLI + MCP + Menu-Bar Agent)**

[![Release](https://img.shields.io/badge/release-v1.1.7-2563eb?style=flat-square)](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.7)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal%20(arm64%20%7C%20x86__64)-111827?style=flat-square&logo=apple)](https://github.com/brandy2015/XYZLCU/releases/latest)
[![Swift & C](https://img.shields.io/badge/Swift%20%26%20C-native-F05138?style=flat-square&logo=swift&logoColor=white)](Sources/)
[![MCP](https://img.shields.io/badge/MCP-stdio%20tools-10b981?style=flat-square)](docs/validation/MCP_DOCTOR.md)
[![i18n](https://img.shields.io/badge/i18n-12%20Languages%20%2B%20RTL-6366f1?style=flat-square)](Integrations/AgentControlCenter/Resources/)
[![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)](LICENSE)

<p>
<strong>English</strong> · <a href="README.zh-CN.md">简体中文</a> · <a href="docs/i18n/README.zh-Hant.md">繁體中文</a> · <a href="docs/i18n/README.ja.md">日本語</a> · <a href="docs/i18n/README.ko.md">한국어</a> · <a href="docs/i18n/README.de.md">Deutsch</a> · <a href="docs/i18n/README.fr.md">Français</a> · <a href="docs/i18n/README.es.md">Español</a> · <a href="docs/i18n/README.pt-BR.md">Português (Brasil)</a> · <a href="docs/i18n/README.it.md">Italiano</a> · <a href="docs/i18n/README.ru.md">Русский</a> · <a href="docs/i18n/README.ar.md">العربية</a>
</p>

</div>

---

**XYZLCU** lets a terminal or Model Context Protocol (MCP) client—such as **Codex**, **Claude**, or **Cursor**—inspect and operate a macOS window while you keep using your mouse and keyboard in another app. Requires **macOS 13+** (Universal `arm64` + `x86_64`).

## Interface Showcase — `XYZLCU.app` (v1.1.7)

The redesigned **XYZLCU** menu-bar control center includes a native card-based **Readiness Check** window, passive permission & MCP diagnostics, one-click Codex MCP registration, live latency telemetry, and **12 native languages** (including full Arabic RTL mirroring) with instant menu-bar switching.

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/assets/agent-readiness-en.png" alt="XYZLCU Readiness Check (English)" width="100%" /><br />
      <sub><b>English</b> — Readiness Check (All Ready)</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/agent-readiness-zh-hans.png" alt="XYZLCU Readiness Check (Simplified Chinese)" width="100%" /><br />
      <sub><b>简体中文</b> — 就绪检查与一键配置</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/agent-readiness-ar-rtl.png" alt="XYZLCU Readiness Check (Arabic RTL)" width="100%" /><br />
      <sub><b>العربية (RTL)</b> — Full Right-to-Left Layout</sub>
    </td>
  </tr>
</table>

## Core Capabilities

| Area | Highlights |
| --- | --- |
| **Daemon & Batch** | Resident daemon (`xyzlcu serve`), `batch` / local `plan` (`run_plan`) with on-Mac waits and assertions, and 5 speed profiles (`normal` / `fast` / `turbo` / `instant` / `hyper`). |
| **Background Control** | Non-foreground `type`, `key`, selector or coordinate `click`, `scroll`, `drag`, and `stroke --background` via Accessibility APIs, plus optional `--unminimize-restore`. |
| **On-Device Vision OCR** | Native Apple Vision OCR (`ocr`, `ocr --private`, `find --ocr`, `click --ocr`, `locate`) with zero cloud dependency. AX grounding is tried before OCR. |
| **Browser DOM Bridge** | Opt-in `dom` bridge for Chrome/Electron (local CDP) and Safari JavaScript. |
| **Safety & Visuals** | Capture-invisible overlays (`sharingType = .none`), physical mouse takeover abort, double-Esc emergency stop, loop breaker, `guide` read-only mode, `session-scope` allowlist & clipboard guard, `screenshot --private`, and six-stage latency telemetry. |
| **Unified Mobile Control** | `xyzlcu mobile` wrapping iOS Simulator (`simctl`) and Android (`adb`), composable inside `batch`. |
| **XYZLCU.app** | Menu-bar control center with redesigned Readiness Check: one-click Accessibility & Screen Recording guidance, Finder reveal, 1.5 s auto-polling, Screen Recording relaunch button, inline emergency-stop resume, and one-click Codex MCP registration with config backup & JSON copy. |
| **12-Language i18n** | Full native localization (`en`, `zh-Hans`, `zh-Hant`, `ja`, `ko`, `de`, `fr`, `es`, `pt-BR`, `it`, `ru`, `ar` RTL) with instant menu-bar switching and zero restart. |
| **Live stream & checked clicks** | Resident in-memory frame stream (`xyzlcu stream`, MCP `live_latest_frame`), AX-checked clicks (`checked-click` / `checked_click`), and `xyzlcu live` bridges to OpenAI Realtime and Gemini Live. See [Live Mode](docs/LIVE_MODE.md). |
| **MCP Integration** | `xyzlcu-core mcp` exposes stdio tools including `run_plan`, `locate`, `locate_click`, `drag`, `stroke`, live stream, and `checked_click` across 3 protocol versions; optional `lane` isolates concurrent agents. `xyzlcu doctor --mcp` verifies binary, handshake, `focus_status`, and client registration. |
| **Update Monitor & Upgrade** | Automatic GitHub Release monitoring in `XYZLCU.app` (on launch + every 6 h, toggleable) with one-click verified upgrade in the menu bar, Readiness UI, and CLI (`xyzlcu update` / `xyzlcu upgrade`), enforcing SHA-256 and Developer ID (`9GZYHL8TWB`) verification before install. |

Released in `v1.1.0`: `hyper` speed, resident frame stream, AX-checked clicks, `xyzlcu live`, plus the live-benchmark fixes. See [Changelog](CHANGELOG.md) and [Live Mode](docs/LIVE_MODE.md).

## Quick Start

### 1. Install or Upgrade (Release `v1.1.7`)

Download `xyzlcu-v1.1.7-macos-universal.zip` and `SHA256SUMS` from [GitHub Releases](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.7):

```sh
shasum -a 256 -c SHA256SUMS
unzip xyzlcu-v1.1.7-macos-universal.zip
cd xyzlcu-v1.1.7-macos-universal
./install.sh
xyzlcu --version && xyzlcu --client-version
```

The release ZIP is the complete package: `xyzlcu`, `xyzlcu-core`, and the full universal menu-bar app `XYZLCU.app` (signed with Developer ID Application, Team 9GZYHL8TWB), plus `install.sh`. `./install.sh` installs `~/.local/bin/xyzlcu` + `xyzlcu-core` and `/Applications/XYZLCU.app`, removes a legacy `/Applications/XYZLCU Agent.app`, and launches the menu-bar app. No Swift/Xcode build is needed.

Both commands should report `1.1.7`. To roll back to the previous installed pair at any time, run `./build.sh --rollback` or `python3 scripts/install_pair.py --rollback`.

### 2. Build from Source

```sh
./build.sh --install
xyzlcu --version
```

### 3. Install `/Applications/XYZLCU.app` (Stable Local Signing)

Use `XYZLCU_AGENT_STABLE=1` so macOS Accessibility and Screen Recording grants persist across rebuilds:

```sh
AGENT_STAGE="$(mktemp -d /tmp/xyzlcu-agent-XXXXXX)" && rm -rf "$AGENT_STAGE"
(cd Integrations/AgentControlCenter && XYZLCU_AGENT_STABLE=1 ./build.sh "$AGENT_STAGE")
rm -rf "/Applications/XYZLCU.app"
ditto "$AGENT_STAGE/XYZLCU.app" "/Applications/XYZLCU.app"
rm -rf "/Applications/XYZLCU Agent.app"  # remove the legacy bundle name, if present
rm -rf "$AGENT_STAGE"
open "/Applications/XYZLCU.app"
```

### 4. Connect MCP & Verify Readiness

```sh
# Register with Codex CLI (or click "Register" inside XYZLCU Readiness Check)
codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp

# Or print JSON config for Claude Desktop / Cursor / other MCP clients
xyzlcu mcp-config

# Run full 4-layer MCP health check
xyzlcu doctor --mcp
```

## Documentation

| Document | Description |
| --- | --- |
| [Agent Quickstart](docs/AGENT_QUICKSTART.md) ([中文](docs/AGENT_QUICKSTART.zh-CN.md)) | Connect Codex, Claude, or Cursor and run your first background edit. |
| [User Guide](docs/USER_GUIDE.md) ([中文](docs/USER_GUIDE.zh-CN.md)) | Focus mode, window locks, permissions, and troubleshooting. |
| [XYZLCU Control Center](Integrations/AgentControlCenter/README.md) | Menu-bar controls, Readiness UI, stable local signing, and 12-language i18n. |
| [MCP Doctor](docs/validation/MCP_DOCTOR.md) | Four-layer `xyzlcu doctor --mcp` diagnostics and registration rules. |
| [Live Mode](docs/LIVE_MODE.md) | `hyper` speed, resident frame stream, AX-checked clicks, and `xyzlcu live`. |
| [Changelog](CHANGELOG.md) | Release history including `v1.1.7`, `v1.1.6`, `v1.1.5`, `v1.1.4`, `v1.1.3`, `v1.1.1`, `v1.1.0`, `v1.0.1`, and `v1.0.0`. |
| [Security](SECURITY.md) · [Contributing](CONTRIBUTING.md) | Security model, permissions, and contribution guidelines. |

## What's New in `v1.1.7`

- **Legacy cleanup**: `xyzlcu cache status` and `xyzlcu cache clean [--dry-run]` now also cover old XYZLCU leftovers: the `macctl` alias and versioned `xyzlcu-<version>` / `xyzlcu-core-<version>` binaries in `~/.local/bin`, old versions under `~/.local/lib/xyzlcu` (the empty directory is removed), `saved-*` backups and other stale entries in `~/.local/bin/.xyzlcu-install`, the legacy `/Applications/XYZLCU Agent.app`, non-socket `xyzlcu-*` temp files in `/tmp`, and old scratch screenshots, HTML/text dumps and QA binaries left directly in `~/.xyzlcu`. Use `--no-legacy` to clean caches only. The output adds `legacyFiles`, `legacyBytes`, `legacyPaths`, `removedLegacy` and `legacyFreedBytes`.
- **Always kept**: `~/.local/bin/xyzlcu`, `~/.local/bin/xyzlcu-core`, `.xyzlcu-install/active`, the rollback slot `previous` (and anything they reference), in-progress `.stage-*` installer directories, `/Applications/XYZLCU.app`, sockets and lock files, and runtime state such as `agent-control.json`, sessions and transactions.
- **Menu and upgrades**: the menu-bar `清理缓存` item shows and removes caches plus legacy leftovers, and `install.sh` (also used by `xyzlcu upgrade`) runs the same cleanup after installing, so upgrades stay clean. Set `XYZLCU_SKIP_LEGACY_CLEANUP=1` to skip it during installation.

## What's New in `v1.1.7`

- **Cache cleanup**: `xyzlcu cache` (or `xyzlcu cache status`) reports cleanable caches under `~/.xyzlcu`: old screenshots in `store_shots`, `shots` and `captures`, temporary `tmp`/`cache` directories, rotated `latency.jsonl.*` backups, and the excess of an oversized `latency.jsonl`. `xyzlcu cache clean [--dry-run]` removes them and trims `latency.jsonl` to its newest 1,000 samples. Runtime state and configuration such as `agent-control.json`, sockets, locks and update status are never deleted.
- **Bounded latency log**: `latency.jsonl` is trimmed atomically to the newest 1,000 samples once it exceeds 512 KB, so it no longer grows without bound.
- **Lower menu-bar idle CPU**: the latency summary is cached by the log's modification time and size, and only the last 64 KB is read when it changes. The idle daemon probe runs every 10 s instead of every 5 s, and immediately when the menu opens.
- **Clean Cache in the menu**: `守护进程与更新` / `Daemon & Updates` gains `清理缓存` / `Clean Cache`, showing the cleanable size and the freed size after cleanup, localized in all 12 languages.
- The README note that described the bundled `XYZLCU.app` as ad-hoc signed now says it is signed with the official Developer ID.

## What's New in `v1.1.5`

- **Compact menu-bar dropdown**: the `XYZLCU.app` menu is reorganized into a shorter, native macOS layout (about 40% shorter) with no features removed.
- **Header**: a 32×32 pt app icon, the bold `XYZLCU` title with the `v1.1.5` version capsule, a higher-contrast subtitle, and one unified status pill (for example `● 运行中 · 开放`) instead of two stacked badges.
- **Telemetry card**: the four status lines under "Security & Scope" become one rounded translucent card showing mode, app scope and clipboard state on the first row, and the dispatch state plus monospaced p50/p95 latency on the second.
- **Speed tier**: the section title and the active tier hint share one line above the five-tier segmented control.
- **Quick controls**: `人工接管` (or `恢复派发` when paused, stopped or taken over) and `紧急停止` (or `重置接管 / 循环熔断` when halted) sit side by side in one two-button bar.
- **Submenus**: `Guide 只读模式` and `允许剪贴板读写` stay at the top level; the other controls move into `控制与策略` / `Control & Policy`, `守护进程与更新` / `Daemon & Updates` and `语言` submenus, localized in all 12 languages including Arabic RTL.
- **Menu-bar logo rendering**: the vector status-item logo is rasterized into 1x and 2x bitmap representations so it displays reliably in the menu bar.

## What's New in `v1.1.4`

- **Menu-bar logo**: the plain-text `XYZLCU` status item is now a crisp vector template logo (a macOS window with a pointer arrow) that adapts to light and dark menu bars, with a small stop badge during Emergency Stop and a dot badge when an update is available.
- **Logo and version in the menu**: the dropdown header shows the `XYZLCU` app icon and a `v1.1.4` version capsule beside the title, in all 12 languages including Arabic RTL.

## What's New in `v1.1.3`

- **Native macOS app icon**: `XYZLCU.app` now ships the silver-metal app icon `AppIcon.icns` (`CFBundleIconFile`), shown in Finder, the Dock, and System Settings.
- **Official Developer ID signing**: `xyzlcu`, `xyzlcu-core`, and `XYZLCU.app` in the release package are signed with `Developer ID Application: Dalian Xinyuzhi Software Development Co., Ltd. (9GZYHL8TWB)` and the hardened runtime (secure timestamp), so macOS Accessibility and Screen Recording grants stay stable across upgrades on every Mac. `build.sh`, `Integrations/AgentControlCenter/build.sh`, and `scripts/package_release.sh` pick up a valid Developer ID Application certificate automatically (override with `XYZLCU_SIGN_IDENTITY` / `XYZLCU_AGENT_SIGN_IDENTITY`) and fall back to local/ad-hoc signing for contributors without one; `XYZLCU_AGENT_ADHOC=1` still forces ad-hoc.
- The Readiness UI "Signing identity" row and `xyzlcu doctor --mcp` recognize a Developer ID signature as stable.
- `scripts/verify_release_archive.py` accepts and records Developer ID signatures (`signature: "developer-id"`, authority, team identifier) as well as ad-hoc contributor archives, and verifies `XYZLCU.app/Contents/Resources/AppIcon.icns`.

## What's New in `v1.1.1`

- **Complete release package**: every GitHub Release ZIP (`xyzlcu-vX.Y.Z-macos-universal.zip`) now bundles the full universal menu-bar app `XYZLCU.app` (12 languages, signed with the official Developer ID) together with `xyzlcu`, `xyzlcu-core`, and a new `install.sh` that installs the CLI pair and `/Applications/XYZLCU.app` in one step, without building on the target Mac.
- The menu-bar app bundle is named `XYZLCU.app` (previously `XYZLCU Agent.app`); the bundle identifier `com.xyztech.xyzlcu.agent.control` is unchanged.
- `scripts/package_release.sh` builds the complete archive, and `scripts/verify_release_archive.py` now requires and verifies the bundled `XYZLCU.app` and `install.sh`.

## What's New in `v1.1.0`

- **5th speed tier `hyper`**: above `instant`, with zero artificial waits, coalesced typing, skipped overlay animation blocking, and a 12-language menu-bar switch (中文「超瞬」). Guide mode, focus locks, `--lane`, and background zero-focus-steal isolation stay enforced.
- **Resident live frame stream**: `xyzlcu stream start|stop|status|frame` and MCP `live_stream_*` / `live_latest_frame` keep a ScreenCaptureKit capture in an in-memory ring buffer.
- **AX-checked clicks**: `checked-click`, `click --verify-target`, and MCP `checked_click` snap drifted coordinates to the labelled control or refuse beyond `--max-drift-pt`.
- **Realtime bridge**: `xyzlcu live` connects OpenAI Realtime and Gemini Live sessions; API keys are read only from environment variables. See [Live Mode](docs/LIVE_MODE.md).
- **Skydive-parity controls (PR #6)**: local `plan` / MCP `run_plan`, multi-agent `--lane` isolation, `locate` / `locate-click`, and background `drag` / `stroke --points`; fixes for background selector clicks, minimized `focus` + `--unminimize-restore`, `--assert-no-contention`, and `ocr --private`.
- **44 MCP tools**, and fixed HTML language switchers across all 12 READMEs.
