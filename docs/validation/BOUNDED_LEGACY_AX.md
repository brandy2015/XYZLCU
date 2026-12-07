# Bounded legacy AX find, menu and dump — 0.14.0-dev.7

## Implementation

Traditional axFind uses exact counted AXWindows and AXChildren slices,
20,000 main-node admissions and 2,048 children per parent. Distinct nodes
are admitted once. The selected-window path retains sameWindow checking.
The existing BFS ordering and title/description/identifier/value matching
are retained. Required metadata transport errors, including individual
AXError placeholders in a successful batched response, refuse incomplete
searches. Explicitly absent/unsupported optional attributes remain valid.
An explicit ordinal is not a uniqueness proof; a caller-limited result
list may truncate. Search numeric parameters must be positive integers
within 20,000; malformed/overflowing input is refused instead of trapped.
This intentionally rejects previously clamped or truncated fractional
or nonpositive index/limit inputs.

Full AX dump uses iterative depth-first traversal, 3,000 admitted nodes,
256 children per node (existing observation slice limit), depth 0...64,
and explicit resourcePartial=true on incomplete traversal including
depth truncation. Shared AX geometry rejects nonfinite/negative sizes
and out-of-range conversions. This is observation output, not exhaustive
identity evidence or a whole-process memory limit.

Traditional explicit menu path: 32 levels, 32 aliases per level,
8,192 UTF-8 bytes total, at most 6,000 child admissions and 2,048
children per parent. Read the complete relevant level, refuse ambiguous
matches, cycles or unproven process. Shortcut search admits at most 6,000
nodes, with the same per-parent width and an 8,192-byte path cap. Required
provider failures refuse discovery. Explicit unsupported/not-implemented
menu action can use existing compatible fallback; other menu press
errors stop rather than dispatch another shortcut route. Existing
focused/independent-session menu restrictions are not relaxed.

These bounds do not cover every AX route, window identity helper, all
deep searches, fingerprints, process memory or total IPC time. Whole-
command deadline and cancellation remain separate. App-wide menu action
is not a window-local operation.

## Actual acceptance — 2026-12-07

MBP arm64, Debug; development baseline a94490f.

- Final unit suite: 134 passed, 0 failed. Includes two new pure tests for
  positive integer bounds, malformed inputs, menu depth/width/byte budgets.
- Final legacy AX fixture after per-attribute error handling: 7 passed,
  1 skipped (external pointer activity), 0 failed. Ordinary find,
  limited list, exact value and actual counter click succeeded. Invalid
  and insufficient budgets refused. A real 2,100-button tree refused
  find/click and wait --gone; full dump marked partial. Earlier pre-final
  run: 8 passed, 0 skipped, 0 failed.
- Earlier regression on this candidate before final metadata refinements:
  CLI/MCP focus policy passed; bounded legacy AX 8/0/0, scroll 8/0/0,
  press 7/0/1 (locked AX window could not be resolved while pointer
  changed), popup boundary 2/0/1 (foreground changed during launch),
  focus 16/3/0 and focus reads 9/1/0 (pass/skip/fail).
  These failures are not established as solely external; retest needed.
- Traditional menu fixture: first attempt 2/0/1 (foreground changed
  before menu operation); second attempt 4/1/1. Oversized 33-level path
  refused. Passive AppKit accessory fixture exposed Apple and application
  menus but not the custom Fixture Menu. Actual path dispatch, shortcut
  callback, duplicate-label and oversized native-menu cases were not
  reached. The exercise is retained for reproduction; no activation or
  input protection bypass was used.

Reproduce:
    swift test --filter IdentityProofTests
    python3 scripts/focus_policy_test.py .build/debug/xyzlcu-core
    for suite in bounded-legacy-ax bounded-legacy-menu bounded-scroll-search bounded-press-search bounded-popup-search focus focus-reads; do
      PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --$suite
    done

No Release build, package, installation, full release regression or
real-application menu acceptance performed. Keep stable 0.13.0.
