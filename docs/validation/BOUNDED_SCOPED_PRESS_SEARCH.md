# Bounded scoped press search — 0.14.0-dev.4

The focused press command now reads metadata separately from AXChildren.
Ordered child arrays are read through provider count and exact bounded
slice calls. At most 12,000 distinct main search nodes, 2,048 children
per parent, 100 descendant caption nodes per candidate and 24,000
descendant caption admissions per invocation are permitted. Caption
lookahead retains the existing depth-three-from-child and traversal
order. Duplicate references are removed before admission. A smaller
explicit --max-nodes is supported; limits above 12,000 are refused.

Required metadata/child reads that fail or exceed the budget refuse
rather than silently truncating the search. An ordinal action stops
after its requested nth matching element with its preceding search
prefix resolved; it does not prove global uniqueness. A list requires
completion within the bounded scoped search. Existing window scope
checks are retained; objects outside the proven scope are excluded.
This is not a proof of exhaustive application-wide discovery. The
separate async path budget (1,024 children per parent) remains in force.

Only focused press search is changed, including CLI/MCP routing through
that verb. Legacy unlocked or ordinary lock searches, select, scroll,
scroll-to, wait, other mutation searches and full AX dump are unchanged.
The budget limits logical node admissions, not all provider IPC, text
bytes, process RSS or elapsed time. A provider can change after search.
No cancellation or permission to replay an uncertain action is added.

## Actual acceptance — 2026-12-07

Apple silicon MBP, Debug build:
- 128/128 Swift unit tests; three new deterministic budget checks.
- CLI/MCP focus policy passed.
- Scoped press fixture: 8/8 checks. Insufficient/invalid node limits
  and incomplete list refused. Ordinary list returned one candidate,
  ordinary press incremented the independent counter once. With 2,100
  native buttons, sync/async/list requests were refused without a new
  worker receipt or counter effect.
- Async path fixture: 5/5; 1,100-button view rejected at the existing
  separate async path stage.
- Local WebKit controls: 12/12; focus: 20/20; agent sessions: 33/33.
  Includes worker interruption, timeout and independent effect checks.
- Aggregate 78 integration checks passed, zero failed or skipped.
  The tests use owned fixtures and do not operate real user documents.

Reproduce:
    swift test --filter IdentityProofTests
    python3 scripts/focus_policy_test.py .build/debug/xyzlcu-core
    for suite in bounded-press-search bounded-async-path web-controls focus agent-sessions; do
      PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --"$suite"
    done

No universal Release build, installation or full release regression
was performed for this candidate.
