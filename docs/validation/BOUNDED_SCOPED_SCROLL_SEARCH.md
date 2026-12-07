# Bounded scoped scroll search — 0.14.0-dev.6

## Scope

- Focused scroll and scroll-to target discovery use the shared complete-prefix search:
  up to 12,000 main nodes, 2,048 children per parent, existing descendant-label
  limits of 100 per candidate and 24,000 total. Full scroll-area discovery
  must complete. A coordinate provider hit must belong to the target window;
  the fallback traversal admits up to 1,200 nodes and 20 levels and refuses
  over-budget child slices instead of using incomplete results. Ancestor
  search permits 60 steps and rejects cycles or cross-window elements.
- The scoped scrollbar helper reads complete bounded immediate children,
  preflights both requested axes before any write, refuses a missing settable
  axis, validates finite values and ranges, rechecks the live area, scrollbar
  and prior value before each write, and verifies the actual value afterward.
  An error or unverified readback stops subsequent writes. Earlier successful
  axes cannot be rolled back. Value readback does not establish physical
  visibility or a complete user workflow.
- Focused scroll-to checks advertised AX action support before dispatch;
  an already visible element does not require a write. Unsupported actions
  may use existing AX routes; other action errors refuse uncertain work.
  Named sessions do not use keyboard-focus fallback. Non-named focused
  fallback remains limited to the selected window and scroll area.
- Coordinate scroll preserves the legacy v/h response aliases, with detailed
  axes readbacks as well. Unfocused legacy scroll routes remain separate.

Budgets are per search, not an aggregate whole-command hard deadline or
memory guarantee. Multiple scroll-to iterations can perform multiple
bounded searches. Refusal after earlier scroll steps is not proof that
no mutation occurred. No global mouse/keyboard fallback or permission
changes were added to scoped operations.

## Actual acceptance — 2026-12-07

Apple Silicon MBP, Debug:

- IdentityProofTests: 132 passed, zero failures. New tests cover numeric
  clamping, boundary no-change plans, fraction/geometry and invalid,
  nonfinite or overflowing inputs.
- Bounded scroll fixture: 8 passed, zero skipped or failed. Actual AppKit
  scroll offset changed consistently with AX scrollbar readback. A scroll-to
  target reported visible without invoking the button. Invalid/insufficient
  search budgets and a 2,100-button fixture refused before additional
  scroll effects. Foreground application and sampled pointer position
  remained unchanged in the successful fixture run.
- Focused press regression: 8 passed, zero skipped or failed.
- Bounded popup regression: 6 passed, zero skipped or failed.
- Native popup selection: 7 passed, zero skipped or failed. Exact option
  readback and independent AppKit callback agree. The previous dev.5
  activity-gate refusal was not reproduced in the fresh fixture; the gate
  remains enabled.
- CLI/MCP focus policy script: passed.

During development the first scroll-offset assertion failed because the
requested direction was already at a scrollbar boundary. A later
scroll-to exercise got AX error -25205 from an unadvertised action.
The implementation now checks advertised action support before dispatch,
without relaxing treatment of uncertain dispatched actions. The final
fixture run passed. Geometry-reported visibility is not independent
pixel-level verification.

Reproduce:
    swift test --filter IdentityProofTests
    python3 scripts/focus_policy_test.py .build/debug/xyzlcu-core
    for suite in bounded-scroll-search bounded-press-search bounded-popup-search popup-selection; do
      PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --$suite
    done

No full release regression, Release build, universal package, installation,
or Safari/Finder/Xcode acceptance was performed for this candidate.
Coordinate fallback and simultaneous dual-axis dispatch have no dedicated
native fixture coverage in this run. Keep 0.13.0 installed for production.
