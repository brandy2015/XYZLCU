# Cooperative command deadline — 0.14.0-dev.8.1

## Implementation

- CommandDeadline is a pure integer monotonic budget; an active execution
  scope uses the minimum of its local budget, enclosing scope, inherited
  daemon wire deadline and private worker absolute deadline. The normal
  local budget defaults to 120,000 ms. XYZLCU_COMMAND_TIMEOUT_MS accepts
  integer 100...120000; invalid or absent settings use the default. C and
  Swift forwarding carry the per-request setting. Time starts at execute,
  not at every earlier phase of CLI input or transport setup.
- Covered AX dispatch calls use throwing deadlineAXPerform /
  deadlineAXSet wrappers immediately before the native call. This includes
  synchronous deep press, private press worker, optional AX actions,
  traditional menu press/shortcut, scroll-to, scoped native popup, web
  choice, table rows, file panel, slider, scrollbar and named text value/
  caret writes. Covered scoped traversals and wait loops check the budget.
  Background PID key pairs check before the pair, not between down/up.
- Worker launch inherits the absolute deadline. A pre-spawn deadline
  refusal records launchFailed when a scoped receipt has been prepared.
  A worker that exits before its terminal receipt update can still leave
  an unresolved receipt. Existing inherited file-lock and receipt semantics
  are preserved. No signal or forced lock release is added.
- Explicit sleep and numeric wait validate finite nonnegative durations
  within Int32.max milliseconds, sleep no longer than the remaining budget,
  and report deadline expiry with exit 75. Existing CLI/MCP batch behavior
  stops on 75; the earlier between-step batch budget remains separate.
- The daemon rejects expired wire deadlines before ordinary commands and
  explicit stop requests. The daemon restores request-specific environment,
  working directory and inherited deadline after handling a request.

## Deliberate limits and compatibility decisions

The implementation is cooperative and main-thread serialized, not a hard
whole-command deadline or asynchronous cancellation of AX IPC. It cannot
interrupt a native call already underway. Earlier operations may have had
effects; expiry is not proof of no effect. Readback may itself be incomplete
after expiry, and a worker receipt can remain unresolved. The original
legacy nonthrowing AX mutation paths, some global/PID events, observation
helpers, pre-execution work, socket connection and other noncooperative
work are not comprehensively covered. Do not claim complete cancellation
or bounded process memory. This version introduces a default 120-second
cooperative budget and rejects previously unsafe negative/nonfinite
explicit sleep durations. No external dependency or deployment target
change. No stable installation or production-daemon change.

## Actual validation — 2026-12-07

Apple Silicon MBP, Debug build:

- IdentityProofTests: 136 passed, 0 failed (two new deterministic deadline
  tests cover inherited minima, exact boundary, invalid values and overflow).
- Transport/command/batch script: all checks passed. The 25-check count
  consists of 12 simulated-client exchanges, the original paired isolated
  daemon case, 2 original CLI/MCP batch cases, 3 added isolated daemon cases,
  3 direct sleep/wait/run cases, and 4 malformed-duration cases. The
  original run printed a miscount of 24; script summary corrected to 25.
  Inherited deadlines stop explicit wait, expired stop is refused, and
  subsequent requests do not inherit an expired budget or override.
- CLI/MCP focus policy: passed.
- Owned AppKit fixture suites (pass/skip/fail):
  - bounded-legacy-ax 8/0/0
  - bounded-async-path 5/0/0
  - bounded-press-search 8/0/0
  - bounded-scroll-search 8/0/0
  - bounded-popup-search 5/1/0
  - popup-selection 6/1/0
  - agent-sessions 33/0/0
  - command-deadline 5/1/0
  Total 78 passed, 3 skipped (external pointer activity), 0 failed.
  Focused deadline wait returned 75, posted zero global events and did not
  change the fixture counter; a subsequent command retained the window
  binding and incremented exactly once. This is not a synthetic stalled
  provider or proof of hard in-flight AX cancellation.

Reproduce:
    swift test --filter IdentityProofTests
    python3 scripts/transport_deadline_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu
    python3 scripts/focus_policy_test.py .build/debug/xyzlcu-core
    for suite in bounded-legacy-ax bounded-async-path bounded-press-search bounded-scroll-search bounded-popup-search popup-selection agent-sessions command-deadline; do
      PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --$suite
    done

Native traditional application menu acceptance remains outstanding.
No Release/universal build, stalled AX provider acceptance, full release
regression, production installation or formal release performed.
