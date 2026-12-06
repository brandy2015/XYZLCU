# Multi-agent transaction stress — 0.13.0-dev.3

## Changes

The private binding/failure and window reservation records are created as
exclusive owner-only temporary files in their destination directory. The
complete bounded data is written before atomic rename. This removes the
previous write-then-chmod publication interval. No power-loss durability
or cleanup of crash-left temporary inodes is claimed. Existing ownership,
scope, foreground, and app/session transaction gates remain mandatory.

Session and application transaction locks validate private regular
inodes. Only would-block errors receive SESSION_TRANSACTION_BUSY or
APP_TRANSACTION_BUSY. Other errors fail closed. The ownership scan
tolerates ENOENT when a session directory disappears during enumeration;
it does not ignore malformed or untrusted ownership records.

An exact pid: selector against an already verified focus binding is an
equality assertion, not a fresh application-name resolution. A mismatched
PID remains a refusal. The actual AX context and focus identity must
still be independently established; this is not permission to retarget.

## Reproduce

    swift test --filter IdentityProofTests
    python3 scripts/focus_policy_test.py .build/debug/xyzlcu-core
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --agent-stress
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --file-panel
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --focus

The stress suite first runs the normal two-process owned fixture checks.
Twenty unique named clients compete in three rounds for two fixture
windows. Each round admits one owner per window. Then four separate
window owners perform ten rounds of verified direct AX writes and
independent fixture readback. A deterministic held session gate must
return the typed pre-dispatch busy error. The test runner alone may
retry bounded, explicitly pre-dispatch busy denials; it never retries
uncertain actions or timeouts. No automatic retry is added to production.

## Actual observations

First stress run: all 60 claims and session gate refusal passed;
sustained writes encountered "App conflicts with the target window".
No global events were created or posted in that refused request. The
error came from re-resolving an app hint against an already selected
target. The exact PID constraint was changed to direct equality under
the verified focus binding. The follow-up run passed 26/26 checks,
including 60 claims, 40 verified writes, 62 typed busy denials, and
6.06 seconds for the stress phase; both owned applications stayed
background. Exact counts/timing vary by run. No real user content was
changed, no applications activated, no permissions changed. The earlier
failure is retained as evidence, not hidden by a retry of the same action.

This is a short controlled contention test using two processes, not a
20-application or 24-hour soak test. Same-application writes still
serialize. The existing slow async worker test verifies lock lifetime
and completion, not termination of a hung production AX provider.
No generic drag, custom web popover, or disabled upload acceptance is
claimed. The pre-existing Safari binding is outside the fixture scope.

Final dev.3 debug regression: 101/101 unit tests; CLI/MCP focus policy
passed; stress integration 26 passed, one skipped (external pointer
movement during fixture launch), zero failed, with 60 claims, 40 verified
writes and 69 typed busy denials (5.67 seconds for the stress phase).
Conflicting explicit PID refusal passed. Native file-panel regression
12/12 and original focus integration 20/20 passed.

The subsequent [50-client bounded stress suite](AGENT_SCALE_SOAK.md)
adds configurable scale, duration, latency and recipient RSS sampling
plus explicit owned-namespace and reservation cleanup checks.
