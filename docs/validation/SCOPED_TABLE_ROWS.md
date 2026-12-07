# Scoped native table rows — 0.13.0-dev.6

## Contract

The CLI table-rows and MCP table_rows require an existing exact focus
binding and an unambiguous native AXTable with a known AXIdentifier.
The three modes are mutually exclusive: inspect, scroll, select.
No mouse/keyboard events, activation, coordinate fallback or clipboard.

    xyzlcu table-rows --table-id ACTUAL_ID --row-offset 0 --row-limit 20
    xyzlcu table-rows --table-id ACTUAL_ID --scroll-fraction 1
    xyzlcu table-rows --table-id ACTUAL_ID --select-index 511 --expected-cell "Actual first cell text"

Use the actual identifier, zero-based index, and exact first-cell text
from the target. An optional XYZLCU_SESSION name uses the existing
named agent binding. MCP table_rows parameters: table_id, row_offset,
row_limit, scroll_fraction, select_index, expected_cell. Read mode
returns at most 50 rows; the AX array count and slice API avoids fetching
the entire AXRows array. Provider-visible and selected rows are bounded.
Missing attributes are not silently interpreted as empty required arrays.

Selection requires a currently provider-visible row. Inspect the
desired page, use a separate scroll action if necessary, inspect again,
then select. Selection replaces the existing selection with one row.
The exact table identity, row parent, row object, index, count, expected
first-cell text and current selection are rechecked before dispatch.
The selection must be writable and the independent scope/activity
checks must pass. Readback verifies the sole selected row and expected
text. Scroll only uses the proven ancestor's vertical scrollbar and
valid normalized fraction; verifies value and unchanged selection.
Do not retry a dispatched but unverified action blindly.

## Actual acceptance

MBP on 2026-12-07: 512-row native AppKit NSTableView using reused
cell views, bounded top and offscreen pages, mismatched-text refusal,
offscreen selection refusal, actual delegate callback after selection,
bottom scrolling with unchanged selection, distant row selection,
same-count reversed data rejecting stale index/text, foreign-window
refusal, named MCP malformed argument refusal and successful
scroll/page/select with independently observed AppKit state.

Initial pre-existing test log reported 11 passed, 1 failed because
the runner supplied an unsupported --no-border flag to focus switch.
Removed that test-only flag and extended acceptance. The follow-up
run reported 15 passed, 0 skipped, 0 failed; 104 Swift unit tests and
CLI/MCP focus-policy regression passed. No production permission or
user binding was changed to run the tests.

## Boundaries

Only a native AXTable exposing the required public AX attributes is
covered. Web virtualized lists, AXOutline, provider-specific list
controls, missing identifiers and inaccessible rows may refuse.
Zero-based index plus first-cell text is not a stable database key:
duplicate text or identical-looking records are not distinguishable
by this API alone. It does not promise an atomic provider snapshot
or prevent external application changes between AX calls. Reobserve
before selection, avoid ambiguous content, and independently verify
the intended business effect. No arbitrary drag support, Safari
subscription upload fix, or background force-activation is claimed.

## Reproduce

    swift test --filter IdentityProofTests
    python3 scripts/focus_policy_test.py .build/debug/xyzlcu-core
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --table-rows

Only use owned disposable fixture data for the integration suite.

Final dev.6 debug regression: 104/104 unit tests, 15/15 table-row
checks, 30/30 agent-session checks, 12/12 file-panel checks, 20/20
original focus checks and CLI/MCP focus policy passed, no skipped
checks.
