# XYZLCU 0.15.2-dev.1 — absorbed upgrade validation

Development-only. Published 0.15.0 assets and stable 0.14.1 are unchanged. This Linux run cannot execute AppKit, Accessibility, or ScreenCaptureKit.

## Linux checks

Run from the repository root after installing a Swift toolchain:

```sh
# Foundation policy compile + assertions for the new modules
./scripts/linux_absorbed_policy_test.sh
```

Linux evidence from this run:

- `swiftc -typecheck` of the new Foundation policy files: exit 0
- `./scripts/linux_absorbed_policy_test.sh`: 25 passed, 0 failed
- `instant` timing assertions compiled with `SpeedProfile.swift` and `CursorHighlightPolicy.swift` on Linux
- `swift test --filter IdentityProofTests`: not runnable here (`xyzlcu.c` needs `mach-o/dyld.h`; IdentityProof imports ApplicationServices)

The full `swift test --filter IdentityProofTests` suite still requires macOS because several existing IdentityProof files import ApplicationServices / CoreGraphics.

## macOS verification for the owner

Do not replace the production install.

```sh
git fetch origin
git checkout cursor/absorbed-upgrade-db43
swift test --jobs 4
./build.sh
./scripts/selftest.sh

xyzlcu_core=./build/xyzlcu-core
XYZLCU_DAEMON=0 "$xyzlcu_core" bench --runs 4
XYZLCU_DAEMON=0 "$xyzlcu_core" session-scope status
XYZLCU_DAEMON=0 "$xyzlcu_core" overlay-capture 2>/dev/null || true

# Overlay invisibility: clones should be visible on screen and absent from
# screenshot --compact unless XYZLCU_OVERLAY_IN_CAPTURE=1.
XYZLCU_SESSION=qa-absorb "$xyzlcu_core" focus start --app com.apple.TextEdit --window-id ACTUAL_ID
XYZLCU_SESSION=qa-absorb "$xyzlcu_core" observe --snapshot
XYZLCU_SESSION=qa-absorb "$xyzlcu_core" guide --ref '#1' --label 'Look here'
XYZLCU_SESSION=qa-absorb "$xyzlcu_core" screenshot --private --compact --out /tmp/xyzlcu-private.jpg

# Takeover: background / lock / named sessions must keep working while the user
# moves the mouse. After a foreground click that moved the shared pointer,
# moving the mouse >30 px must fail later dispatch with USER_MOUSE_OVERRIDE.
# Double-Esc must stop later mutations.
# Repeat the same click three times; the third must fail with LOOP_IDENTICAL_CLICK.

XYZLCU_MODE=guide XYZLCU_DAEMON=0 "$xyzlcu_core" click 10 10
# must refuse with GUIDE_REFUSES_MUTATION
```

Record PASS/SKIP/FAIL, macOS version, and whether Screen Recording / Accessibility were already granted. Do not mark live overlay pixels, Escape-tap delivery, or private-capture masking complete from this Linux PR alone.

## Open gates

Live ScreenCaptureKit helper exclusion, foreground mouse-override abort, daemon double-Esc without the Agent app, loop-breaker persistence across daemon restarts, and named-session refusal of the new mutating helpers remain for Mac acceptance. Background sessions must not abort merely because the user moved the mouse.
