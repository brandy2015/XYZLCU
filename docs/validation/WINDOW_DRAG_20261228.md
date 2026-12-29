# Window dragging on macOS

Local changes over `5069c01` on arm64 macOS 27.3, Xcode 27.3 and Swift 6.4.4. Deployment target macOS 13. The installed RC3, build 47, remained running. No installation, release, permission change or login-item change.

## What reproduced

The task panel already allowed background dragging. Its app icon was an NSImageView whose `mouseDownCanMoveWindow` and `acceptsFirstMouse` both returned false. Most of the header consists of controls. The new grip occupies the first 11 points above them and remains available when the draft switcher replaces the icon. The icon, grip and floating progress handle accept a first press. AppKit handles movement within the panel. No global drag listener was added.

An isolated AppKit test used the project’s offline planner and the original or modified views. Each synthetic gesture requested 18 points to the right in six steps on a test-owned window. The test checked idle input, window ownership at both ends and the released button state, then read the window frame. Results are horizontal deltas in points.

| Surface | Original | Modified |
| --- | ---: | ---: |
| Ordinary titled test panel | 17 | 17 |
| Main app icon | 0 | 17 |
| New top grip | n/a | 17 |
| Floating progress icon | unmeasured | 17 |

Vertical delta was zero and the button was up after each completed gesture. The first two runs stopped before the header step because a reused window failed the harness precondition. A fresh fixture passed the preconditions for the grip and progress icon. No input was sent to a failed target. The comparison does not establish an operating-system-wide drag failure or a hardware fix.

The visible installed panel measured 588 × 272 points. A runtime snapshot showed a passive key-down event tap for the core and no active XYZLCU mouse filter. This observation covers only that instant. Apple's references describe [view dragging](https://developer.apple.com/documentation/appkit/nsview/mousedowncanmovewindow), [event tap options](https://developer.apple.com/documentation/coregraphics/cgeventtapoptions) and [button state](https://developer.apple.com/documentation/coregraphics/cgeventsource/buttonstate%28_%3Abutton%3A%29).

## Pointer safety

- A new shared-pointer move, click or drag checks both HID and combined session state. A held left, right or center button produces `POINTER_IN_USE`. Checks are snapshots and cannot exclude a later race. Recording playback and AX-only controls use separate paths.
- A background PID stroke resolves every sample against one frame before moving or pressing. Once down has been posted, a failed movement triggers one guarded release attempt at the last posted point. Only the release skips the deadline. A stop, lost scope or changed target may prevent the release. Event posting has no application acknowledgement. Inspect the target before any later action.
- The core self-test injects held-button states. Stroke tests use closures to simulate success, invalid coordinates, failed press, interruption and release refusal. They send no input to another application.

## Local results

| Check | Result |
| --- | --- |
| SwiftPM | 599 tests on the starting revision. All 604 passed in each of Debug and Release after the change. |
| AppKit | `--selftest` passed with 12 localizations including RTL, panel widths 430 and 588, and progress widths 324 and 376. `--selftest-unified` passed. The development app reported `notFound` for its login item. This does not establish the installed app’s login status. |
| Offline tasks | All six position and six compact scenarios passed with a fake planner. These tests reposition windows programmatically. The synthetic drag comparison above used separate fixtures. |
| CLI and MCP | 132 core checks, CLI and MCP routing, 68 identity and transport assertions, and MCP Doctor passed using the rebuilt universal pair in an isolated build tree. |
| Local app ZIP | Built with `scripts/build_xyzlcu.sh`. The extracted app and helper passed strict signature verification for arm64 and x86_64. The helper matched the separate core byte for byte. Both app self-tests passed again after extraction. |

The local ZIP has SHA-256 `8c2f596e45fb7e12f02b3ebfc7f651715b536be0a4581a2b5ede09e99c991602`. It retains the branch version marker `2.0.0-rc.3` and build 47. This is a separate ad-hoc signed development build, without notarization or an App Store archive.

SwiftPM reported pre-existing warnings in `CaptureFrameStateTests.swift` and `MCPDoctor.swift`. A separate probe of the JSON scanner accepted a normal registration and rejected excessive depth and node count under both `-Onone` and `-O`. The warning sites are unchanged. The first command-line harness run lacked process identity access and its expected build directory. The complete isolated rerun used the real pair without those skips. A sandboxed build also reported SDK macro loading warnings. The deliverable uses the clean rebuild.

## Recheck

Run from the repository root on a development Mac. Use a new output location for the local application. The build steps do not install the app.

```sh
swift test
swift test -c release
XYZLCU_SIGN_IDENTITY=- ./build.sh
bash scripts/selftest.sh
bash scripts/test-codex-flow.sh --progress-position
bash scripts/test-codex-flow.sh --compact
XYZLCU_AGENT_ADHOC=1 bash Integrations/AgentControlCenter/build.sh "$PWD/build/drag-check" "$PWD/build/xyzlcu-core"
"$PWD/build/drag-check/XYZLCU.app/Contents/MacOS/XYZLCUAgent" --selftest
"$PWD/build/drag-check/XYZLCU.app/Contents/MacOS/XYZLCUAgent" --selftest-unified
```

For hardware acceptance, use an otherwise idle test session. Open a blank document in another application. Move that window by its exposed title bar with the XYZLCU panel shown, then hidden. Move the XYZLCU panel by the logo and the grip. Switch to a saved draft and try the grip again. In Practice, collapse to floating progress, drag the icon, expand via the text and stop the task. Expect the target window alone to move and the pointer to release normally. Confirm text selection, the document picker and buttons remain independent. Repeat on a trackpad and with a mouse. Hardware, other Macs, Intel execution and the macOS 13 runtime remain unverified.
