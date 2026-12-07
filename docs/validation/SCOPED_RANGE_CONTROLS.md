# Scoped native slider movement — 0.13.0-dev.8

## Contract

Use the exact AXIdentifier of a native AXSlider in an existing focus
session. Discovery is bounded and excludes AXWebArea, tables, outlines,
sheets and other window/menu/application boundaries. Require reciprocal
ancestry to the original document window.

    xyzlcu range-control --range-id ACTUAL_ID
    xyzlcu range-control --range-id ACTUAL_ID --expected-value 25 --set-value 75

MCP range_control accepts range_id and either neither or both of
expected_value/set_value (finite numbers, not booleans). The numerical
examples are fixture values. Read the actual identifier, old value,
minimum and maximum before a real operation. A mutation requires an
enabled writable numeric AXValue with a finite range, exact old value,
and a desired value in range. Repeat identity and state checks under
existing transaction gates and check scoped input activity before
dispatch. Equal requested and expected values are a no-op.

The public AXUIElementSetAttributeValue operation changes the exposed
value, not the pointer position. The same slider must read back the
exact new value and unchanged bounds. Provider rounding or an
unconfirmed write fails closed; never retry a dispatched uncertain
result blindly. verified indicates AX value observation, not business
verification. businessVerified remains false.

Public API reference:
https://developer.apple.com/documentation/applicationservices/1460434-axuielementsetattributevalue
https://developer.apple.com/documentation/applicationservices/kaxvalueattribute

## Actual acceptance

2026-12-07 on the authorized Apple silicon MBP: initial 9 checks
passed. Extended 11/11 checks passed, no failures or skips.
Two document windows expose native NSSliders with range 0–100,
initial values 25, and a disabled slider at 10. CLI moves the first
slider to 75 with one actual AppKit callback; equal value is a no-op.
Stale expected value, invalid numbers, incomplete pairs, out-of-range
values, disabled control and foreign window all refuse. The named MCP
session reads and moves the second slider to 50 with exactly one
additional callback. Boolean, missing and unknown MCP arguments refuse.
Fixture state independently confirms both sliders and the disabled
control. Neither fixture became frontmost. No global input fallback.

104 Swift unit tests and CLI/MCP focus-policy regression passed in
the initial debug run.

## Boundaries

This is native slider value setting, not general drag-and-drop.
No arbitrary pointer trajectories, cross-app drop, item reordering,
web slider or Safari file upload guarantee is provided. App-specific
controls must expose their own usable semantic AX interface. Apple
provides AX attribute mutation and standard actions, but this work
has not established a general public AX drag/drop contract.
No production page or user file was modified in the fixture tests.

Reproduce:
    swift test --filter IdentityProofTests
    python3 scripts/focus_policy_test.py .build/debug/xyzlcu-core
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --range-controls

Final dev.8 debug regression: 104/104 Swift unit tests, 11/11 range
checks, 12/12 web checks, 15/15 table checks, 30/30 agent-session
checks, 12/12 file-panel checks and 20/20 focus checks, zero skips.
CLI/MCP focus policy passed.
