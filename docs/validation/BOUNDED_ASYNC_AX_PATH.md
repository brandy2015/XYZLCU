# Bounded asynchronous AX path — 0.14.0-dev.3

The existing asynchronous AXPress path discovery used to fetch whole
AXChildren arrays and grow its queue before the visited-node limit.
It now uses provider count and exact bounded slice reads, at most 20,000
scheduled distinct nodes, 1,024 children per parent and 64 path indices.
Deduplication precedes scheduling. If an array is too wide, a required
read fails, or the budget is exhausted before finding the exact AX
object, refuse before launching a worker or preparing a new receipt.
Do not truncate child arrays and choose a different target.

The worker validates canonical nonnegative decimal path indices and
encoded length, reads only one exact child at each path step, and
rejects invalid paths, cycles, over-width parents and missing indices.
Existing role/label, process/window identity, enabled AXPress, focus,
inherited transaction gates and receipt checks remain in effect.
The index path is still provider-dependent; this is not new proof
of stable business-object identity across a provider reorder.

Limits apply to asynchronous path discovery and worker-side traversal,
not the initial deepAXSearch, other mutation searches, all AX arrays,
total process memory, or a hard wall-clock deadline. Large or unusual
providers may now fail closed rather than launching a worker. Do not
retry by weakening scope or forcing an alternative input route.

## Actual validation (2026-12-07)

Apple silicon MBP, Debug build: 125/125 Swift unit tests and CLI/MCP
focus policy passed. Three new path-budget tests cover width, remaining
capacity, canonical indices, malformed/oversized paths and depth.

Agent-session integration: 32 passed, 1 skipped, 0 failed. Existing
async success, receipt diagnostics, interrupted worker outcome and
250 ms timeout with independently observed later effect passed.
The owned 1,100-button native view: 4 passed, 1 skipped, 0 failed.
An over-width path was refused before a new receipt or button effect;
the fixture counter was unchanged. Both skips were external pointer
comparisons. An earlier fixture run failed because the test selected
the 300-button configuration using a command ID instead of the
operation name; a disposable fixture action was dispatched in that
run. Fixed the fixture and reran; no production policy was relaxed.

Reproduce using disposable fixtures only:

    swift test --filter IdentityProofTests
    python3 scripts/focus_policy_test.py .build/debug/xyzlcu-core
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --agent-sessions
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --bounded-async-path

No universal Release build, installation, Intel execution or endurance
claim for this candidate.
