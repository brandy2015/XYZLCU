# Scoped custom webpage choices — 0.13.0-dev.7

## Contract

Use only an already-open group with an exact exposed AXGroup name, an
exact enabled AXButton inside it, and a separate button whose AXTitle
changes from a unique known old value to a unique expected new value.

    xyzlcu web-choice --web-group "Plan options" --item "Annual" \
        --before-title "Plan: Monthly" --after-title "Plan: Annual"

The names above belong to the disposable fixture, not App Store Connect.
Use actual inspected labels from your own authorized document. The command
requires an existing focus session; named sessions are supported.
MCP web_choice accepts precisely group, item, before_title, after_title
strings. The group must already be open. Use a separately verified
trigger action to open it, then reobserve. Do not toggle blindly.

The command uses the existing session/app transaction gates. Bounded
AXChildren enumeration is confined to the original window; exactly
one AXWebArea is required, nested web areas are unsupported. Actual
group, item and state marker paths require reciprocal AXParent and
AXChildren membership, checked again before dispatch. Other same-window
wrapper nodes can be flattened by WebKit and need not have reciprocal
parents, but cannot authorize an action. Both marker titles must differ;
the new title must not already exist. The target must advertise enabled
AXPress and nonempty geometry; the group/option and separate state
button must remain the same AX objects at the pre-dispatch check.
Original scope/activity rules remain mandatory.

Only one AXPress is sent. The same state marker must expose the exact
expected new title and the group must disappear from the bounded tree.
verified=true means those AX observations succeeded; businessVerified
is always false. An AX error or unverified result may have been
dispatched. Do not infer nonexecution or automatically replay.

## Actual local WebKit acceptance

Tests use an owned WKWebView with HTML loaded from an in-memory string,
not an external website. The fixture exposes a labelled group with
Monthly, Annual, and disabled Unavailable buttons and a decoy Annual
button outside the group. Fixture-only JavaScript publishes independent
selection/toggle/decoy counters; production does not evaluate JavaScript.

Initial diagnostic runs: baseline AXPress successfully opened the
group. Two subsequent launches failed the existing foreground-snapshot
equality assertion while the fixture reported never frontmost. The new
web suite records such unrelated foreground changes as SKIP rather than
PASS; existing other suites keep their strict check. Foreground and
scope guards on production mutations are unchanged. One initial choice
failed closed on WebKit AXUnknown -> AXStaticText with a flattened
reported parent; no choice was dispatched. Discovery now deduplicates
same-window nodes, and reciprocal ownership is required for actionable
paths instead of unrelated wrapper edges. An extended test initially
found the DOM loaded before the AX trigger was published; read-only AX
readiness polling was added before any opening press.

Final specialized run: 12 passed, zero skipped, zero failed. CLI
choice and named MCP choice each changed the independent fixture count
exactly once; decoy count stayed zero. Disabled/missing choices,
stale marker/closed group, foreign window and malformed MCP parameters
refused without a selection count change. Both choices read back the
expected state and group closure. No fixture activation was observed.

## Limits

This narrowly supports button-based custom groups with the explicit
AX structure described above. It does not cover arbitrary ARIA
listboxes, portal overlays, nested frames, dynamically recreated
state markers, invisible/ambiguous controls, or all Safari sites.
AX geometry is not independent proof of visual visibility. The
caller must identify the correct business context before acting.
No actual App Store Connect subscription data was changed. The
disabled Safari upload confirmation remains unresolved. No global
input, browser script injection, generic drag, or forced activation
is added. No hard worker deadline is added.

## Reproduce

    swift test --filter IdentityProofTests
    python3 scripts/focus_policy_test.py .build/debug/xyzlcu-core
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --web-controls

Final dev.7 debug regression: 104/104 unit tests, 12/12 web-control
checks, 15/15 table-row checks, 30/30 agent-session checks, 12/12
file-panel checks, 20/20 original focus checks and CLI/MCP focus
policy passed. No skipped checks in the final regression.
