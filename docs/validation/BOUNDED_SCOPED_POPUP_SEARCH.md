# Bounded scoped native popup search — 0.14.0-dev.5

## Scope

Focused select uses the existing complete-prefix press budget with an explicit
popup role allowlist. It preserves ordinal selection rather than claiming global
uniqueness. Candidate search permits at most 12,000 scheduled nodes and 2,048
children per parent, with existing caption limits. Window-menu discovery reads
metadata separately and exact child slices, deduplicates before scheduling, and
permits at most 12,000 nodes and 2,048 children per parent per search. Explicit
popup child lists are capped at 2,048. Menu-item discovery uses at most 1,024
node admissions (including root); a required read failure propagates even if an
earlier matching item was found. Exact item and existing scope/activity checks
remain in force.

These are per-search admission budgets, not global IPC, elapsed time, memory,
or whole-command limits. A failure after opening the popup does not prove that
the opening AXPress never occurred. Inspect and do not replay uncertain work.
No permission change or global input fallback was added. Unfocused select,
scroll/scroll-to, traditional menu bar and other searches remain separate.

## Actual acceptance — 2026-12-07

MBP arm64, macOS 27.2.1, Xcode 27.2, Swift 6.4.2, Debug:
- 129/129 IdentityProofTests passed, including a new throwing required-read
  regression after an earlier exact item match.
- Bounded native popup fixture: 6 passed, 0 skipped, 0 failed. Verified
  no-op for the current selection, invalid/insufficient node budget refusals,
  and 2,100-button tree refusal without new worker receipt or selection callback.
  Background launch preserved the frontmost app and sampled pointer position.
- Previous scoped press regression: 8 passed, 0 skipped, 0 failed, including ordinary counter increment and 2,100-button tree refusal.
- Separate real native choice exercise: 4 passed, 1 skipped, 1 failed.
  External pointer contention caused the pointer comparison to skip; actual
  Monthly-to-Annual request returned exit 6, "Target or discrete input activity
  is uncertain; no AX mutation sent." This is a safety-gate refusal, not proof
  of a successful item selection. No protection was weakened. The test must be
  rerun against a fresh owned fixture with no conflicting input.

Reproduce:
    swift test --filter IdentityProofTests
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --bounded-popup-search
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --bounded-press-search
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --popup-selection

No Release build, universal packaging, installation or full release regression
has been performed for this candidate. Retain 0.13.0 for production.
