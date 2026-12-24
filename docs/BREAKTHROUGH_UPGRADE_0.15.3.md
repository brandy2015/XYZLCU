# XYZLCU breakthrough upgrade (0.15.3-dev.1)

Development-only continuation of `cursor/absorbed-upgrade-db43` at `9dc98a2`. This is not a stable release, not a production install, and not macOS GUI acceptance. Published 0.15.0 assets and stable 0.14.1 stay unchanged.

## What this version adds

1. **Complete non-foreground background control.** `key --background`, selector-based `click --background` (`AXPress` / `AXShowMenu` / `AXConfirm`), and `scroll --background` keep the existing AX-then-PID routes. Named sessions stay AX-only. Dock-minimized windows remain refused unless `--unminimize-restore` is set; that flag restores the window, runs the command, then re-minimizes it. Background routes still refuse to steal foreground focus or move the user's cursor.
2. **On-device Apple Vision OCR.** `xyzlcu ocr` captures one window, runs `VNRecognizeTextRequest` locally, and returns text blocks with confidence plus window-relative and global point boxes. Default languages are `zh-Hans` and `en-US`. `find --ocr` and `click --ocr` fall back to a unique OCR hit when AX cannot see the text. Full screenshots are not sent to an LLM.
3. **Optional browser DOM bridge.** `xyzlcu dom status|query|text|click|type|eval` talks to Chrome / Electron through a loopback DevTools endpoint (`--cdp-port` or auto-discovery of 9222 / 9229 / 9333). Safari JavaScript requires `--safari` or `XYZLCU_SAFARI_JS=1` and the user's "Allow JavaScript from Apple Events" setting. Guide mode keeps `status` / `query` / `text`. Session-scope allowlists still apply. `eval` requires `--allow-eval`.
4. **Agent menu-bar control center.** The redesigned header pills stay intact. The menu now shows Guide mode, session-scope / clipboard guards, takeover / loop-breaker status, and a compact p50/p95 latency line from `~/.xyzlcu/latency.jsonl`. Toggles call `guide-mode`, `session-scope clipboard`, and `loop-reset`.
5. **Unified mobile control.** `xyzlcu mobile` (also usable inside `xyzlcu batch`) wraps `xcrun simctl` and `adb` for `devices`, `screenshot`, `tap`, `swipe`, `type`, `key`, `open-url`, and `launch`. Public `simctl` has no HID tap/swipe/type/key verbs, so those iOS input commands refuse with `MOBILE_IOS_INPUT_UNAVAILABLE` unless `XYZLCU_MOBILE_IDB=1` and `idb` is installed. Android input uses `adb shell input`.

Pure policy, parsers, matchers, and command builders live in `Sources/IdentityProof/`. Runtime wiring lives in `Sources/xyzlcu/BreakthroughRuntime.swift`, `VisionOCRRuntime.swift`, `BrowserDOMRuntime.swift`, and `MobileControlRuntime.swift`.

## Safety gates that stay in force

- `XYZLCU_MODE=guide` and the `~/.xyzlcu/guide-mode.json` toggle refuse mutating commands. Read-only `ocr`, `dom status|query|text`, and `mobile devices|screenshot` stay available.
- Named sessions refuse PID / DOM mutation / mobile routes.
- `replay --timing` remains a read-only latency table and is still exempt from global-input refusal.
- The loop breaker still records an action only after the command succeeds.
- Production overlays stay capture-invisible (`sharingType = .none`) unless `XYZLCU_OVERLAY_IN_CAPTURE=1`.
- Uncertain dispatched actions are not replayed.

## Linux verification vs macOS acceptance

This cloud environment compiled the new Foundation policy modules with Swift 6.0.3 and ran:

```sh
./scripts/linux_breakthrough_policy_test.sh
./scripts/linux_absorbed_policy_test.sh
```

Linux evidence from this run:

- `swiftc -typecheck` of the new Foundation policy files: exit 0
- New XCTest sources typechecked against a Foundation-only IdentityProof module: exit 0
- `./scripts/linux_breakthrough_policy_test.sh`: 27 passed, 0 failed
- `./scripts/linux_absorbed_policy_test.sh`: 27 passed, 0 failed

The full `swift test --filter IdentityProofTests` suite still requires macOS because several existing IdentityProof files import ApplicationServices / CoreGraphics. AppKit, Accessibility, ScreenCaptureKit, Vision, CDP, Safari JavaScript, `simctl`, and live `adb` device sessions need a Mac or an attached device.

## macOS verification for the owner

Do not replace the production install.

```sh
git fetch origin
git checkout cursor/breakthrough-upgrade-0.15.3-938f
swift test --jobs 4
./build.sh
./scripts/selftest.sh

xyzlcu_core=./build/xyzlcu-core
XYZLCU_DAEMON=0 "$xyzlcu_core" version
XYZLCU_DAEMON=0 "$xyzlcu_core" guide-mode status
XYZLCU_DAEMON=0 "$xyzlcu_core" ocr --app com.apple.TextEdit --lang zh-Hans,en-US
XYZLCU_DAEMON=0 "$xyzlcu_core" key --background --app com.apple.TextEdit return
XYZLCU_DAEMON=0 "$xyzlcu_core" click --background --app com.apple.TextEdit --role AXButton --title OK
XYZLCU_DAEMON=0 "$xyzlcu_core" scroll --background --app com.apple.TextEdit 0 3

# Minimized windows must refuse unless restore is explicit:
XYZLCU_DAEMON=0 "$xyzlcu_core" key --background --app com.apple.TextEdit --unminimize-restore return

# Guide mode refuses mutations and still allows OCR:
XYZLCU_MODE=guide XYZLCU_DAEMON=0 "$xyzlcu_core" click --background --app com.apple.TextEdit 10 10
XYZLCU_MODE=guide XYZLCU_DAEMON=0 "$xyzlcu_core" ocr --app com.apple.TextEdit

# Optional DOM bridge, owned loopback Chrome only:
# google-chrome --remote-debugging-port=9222 --user-data-dir=/tmp/xyzlcu-chrome
XYZLCU_DAEMON=0 "$xyzlcu_core" dom status --cdp-port 9222
XYZLCU_DAEMON=0 "$xyzlcu_core" dom query --cdp-port 9222 --selector title

# Mobile, owned simulator / emulator only:
XYZLCU_DAEMON=0 "$xyzlcu_core" mobile devices --platform ios
XYZLCU_DAEMON=0 "$xyzlcu_core" mobile devices --platform android

# replay --timing remains read-only:
XYZLCU_DAEMON=0 "$xyzlcu_core" replay --timing
```

Record PASS/SKIP/FAIL, macOS version, and whether Screen Recording / Accessibility were already granted. Do not mark live Vision OCR, CDP, Safari JavaScript, Agent menu toggles, Simulator input, or minimized-window restore complete from this Linux PR alone.

## Open gates

Live background key/click/scroll against real apps, Vision OCR accuracy and latency, Chrome CDP and Safari JS on an owned page, Agent menu layout on macOS, Simulator/`adb` device control, and `--unminimize-restore` re-minimize behaviour remain for Mac acceptance.
