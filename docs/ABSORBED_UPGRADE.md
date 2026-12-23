# XYZLCU absorbed upgrade (0.15.2-dev.1)

Development-only synthesis of public patterns from five open-source macOS computer-use projects. This is not a stable release, not a production install, and not macOS GUI acceptance. Base: `cursor/0.15.0-agent-control-center-5b2f` at `12aaf6a`.

## What was studied

| Repo | Role | Adopted | Skipped |
| --- | --- | --- | --- |
| [DioxusLabs/accessibility-cli](https://github.com/DioxusLabs/accessibility-cli) | Rust CLI; macOS PID input + window capture | Public `CGEvent` field `eventTargetUnixProcessID` on PID-posted events; keep window-id stamps already used by XYZLCU; refuse display-crop fallback for window/private capture | SkyLight `SLEventPostToPid`, CGS/SLS private capture, deprecated `CGWindowListCreateImage` |
| [tonyd2wild/freefall](https://github.com/tonyd2wild/freefall) | Electron overlay agent | Overlay capture invisibility plus SCK helper exclusion; mouse override `>30 px` only after the agent moved the shared pointer; keep XYZLCU's existing 600 ms double-Esc detector; identical-click, duplicate-type, and A-B-A-B loop breakers | Voice pipeline, VLM planner, Windows `SendInput`, HUD-only 450 ms Esc listener |
| [walidboulanouar/freefall](https://github.com/walidboulanouar/freefall) | Voice/screen agent | Six-stage latency table; `bench` / `replay --timing`; Guide as a session-wide non-mutating mode; private single-window capture that never falls back to the whole display | Voice, LLM brain, Drive mode, Python runtime |
| [dnakov/computer-use](https://github.com/dnakov/computer-use) | Swift HID CLI with sessions | Optional session app allowlist; clipboard guard composed with lock / named sessions | HID-first control, hiding other apps, whole-machine exclusive lock, named-session coordinate fallback |
| [gxcsoccer/axon](https://github.com/gxcsoccer/axon) | Swift CLI/HTTP hybrid | Explicit hybrid route plan: AX first, PID only outside named sessions, clipboard only when allowed; CJK stays on AX write when possible | AppleScript/JXA as the default first layer, automatic coordinate fallback, HTTP control server, named-session clipboard paste |

## How the new pieces fit XYZLCU

XYZLCU remains a local CLI + resident daemon + menu-bar Agent app. New policy lives in `Sources/IdentityProof/` so it can be unit-tested without AppKit. Runtime wiring lives in `Sources/xyzlcu/AbsorbedRuntime.swift` and the existing overlay / input / screenshot paths.

1. **Capture-invisible overlays.** Cursor clones, keyboard clones, target marks, and the focus border set `NSWindow.sharingType = .none` by default. `XYZLCU_OVERLAY_IN_CAPTURE=1` restores `.readOnly` for debug screenshots. Overlays stay visible to the human. ScreenCaptureKit can still capture `sharingType = .none` windows, so display/region filters also exclude XYZLCU helper applications. Window-only filters already omit other processes.
2. **User takeover.** Mouse override (`>30 px`) applies only after a foreground command itself moved the shared pointer. Background, lock, and named sessions leave the user's pointer alone, so ordinary mouse use does not abort those routes. The daemon installs a listen-only Escape tap when the OS allows it; two Esc presses write `~/.xyzlcu/user-takeover.json` and trip the existing emergency-stop admission. Already-posted actions are not undone or replayed. `XYZLCU_TAKEOVER_GUARD=0` disables the mouse check.
3. **Loop breaker.** A third identical click (within 18 px), a repeated typed string, or an A-B-A-B click pair refuses further dispatch. State is `~/.xyzlcu/action-loop.json`. `XYZLCU_LOOP_BREAKER=0` disables it.
4. **Latency telemetry.** Each command appends a local JSONL sample under `~/.xyzlcu/latency.jsonl` with `observe`, `transport`, `dispatch`, `appResponse`, `verify`, and `total`. `xyzlcu bench` prints a table plus p50/p95. `xyzlcu replay --timing` prints the same table. Event-stream `replay file.jsonl` is unchanged.
5. **Guide / dry-run / background.** Existing `guide` and `dry-run` stay. `XYZLCU_MODE=guide` refuses mutating commands for the whole session.
6. **Private capture.** `screenshot --private` requires a window/app/lock target, uses the existing ScreenCaptureKit window route, and refuses display or region fallback.
7. **Background PID targeting.** PID mouse/keyboard events now also stamp the public `eventTargetUnixProcessID` field. Named sessions still refuse PID / HID / clipboard fallback.
8. **Session scope.** `xyzlcu session-scope allow|status|clipboard|clear` stores an optional bundle-id allowlist in `~/.xyzlcu/session-scope.json`. An empty list is unrestricted. Clipboard writes still fail closed for named sessions and strict locks without `--allow-global`.
9. **Hybrid routing.** `HybridRoutePolicy` records the allowed layers. Auto background order is Accessibility then PID. AppleScript is never auto-selected. Named sessions stay AX-only.

## Intentionally unchanged

- Four speed profiles and Agent menu-bar restart controls. `instant` is now hover 0 / click 1 / key 1 / double-click gap 3 / drag step 0 ms; explicit `--hold` and `--delay` still override.
- Resident daemon, `batch -c`, AX-first inspection, compact screenshots
- Per-app cursor / keyboard clones, badges, click/scroll highlights
- `type --background` target resolution
- Named-session AX-only rules, window reservation, no automatic replay of uncertain actions
- Existing 330 IdentityProof tests

## Linux verification vs macOS acceptance

This cloud environment can compile Foundation policy and run the new unit tests with a Linux Swift toolchain. AppKit overlays, ScreenCaptureKit private capture, the Escape tap, and live PID events need a Mac. See `docs/validation/ABSORBED_UPGRADE_0.15.2_DEV1.md`.
