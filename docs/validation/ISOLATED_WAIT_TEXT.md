# 0.14.0-dev.8.4 isolated focused wait-text

Date: 2026-12-07; Apple silicon MBP. Base 2cbef089747d0ed109486ad152264fe6c236a9f8.

## Implementation and use
- Opt in with XYZLCU_READ_ISOLATION_MS=100...10000 on a standalone wait-text request routed to the current daemon. A previously established focused window is required. The existing default path is unchanged when the variable is absent.
- ReadIsolationPolicy restricts arguments and option grammar. No mutation, batch script, arbitrary executable, cached AX reference or bypass option is accepted by the isolated reader.
- The daemon launches its own core via posix_spawn, with close-on-exec descriptor policy, /dev/null stdin and separate nonblocking stdout/stderr pipes. Child inherits absolute deadline and original focus session, PID, process birth and window ID. The child and parent check binding; result is discarded when expired, incomplete or stale. Combined captured output is capped at 1 MiB, not a process-memory cap.
- The effective reader budget is the minimum of the isolation budget, inherited wire deadline and configured command budget. Parent polling uses monotonic time. Only the exact owned unreaped read child may be sent SIGKILL at timeout. No signal is sent to the target provider or an AXPress worker. A pending child is reaped nonblocking on subsequent daemon requests; a new reader is refused while the previous child remains unreaped. Signal delivery or exit is not asserted merely from the timeout return.
- Explicit isolation does not fall back to a direct read when the current daemon is unavailable, old, or direct mode is requested. Named sessions use separate direct/MCP execution and do not participate in this daemon feature. Standalone scope only; local CLI batch paths cannot claim isolation. MCP individual wait-text requests may forward the option through a current daemon.
- This is a bounded caller-side read isolation mechanism. The sequential daemon still waits for the selected read until completion or the budget, and other requests are not concurrently dispatched. Process launch, local OS scheduling, final checks and socket reply can add latency. This does not cancel the recipient's accessibility callback, provide a real-time guarantee, isolate every AX read, or safely cancel synchronous writes.

## Actual acceptance
Final Debug: 140 IdentityProofTests; 25 transport/command/batch checks; 7 isolated routing checks; 8 owned native GUI checks; all passed, zero failures/skips. CLI/MCP focus policy also passed.

Native fixture deliberately pauses an accessibility label getter for up to two seconds until a release file appears. Both runs reached the paused getter, received READ_WORKER_DEADLINE_EXPIRED rather than a false gone result, queried the daemon before releasing the fixture, then resumed normal read with original binding and unchanged counter.

| Run | Budget ms | Read return ms | Next daemon version query ms |
| --- | ---: | ---: | ---: |
| Initial | 600 | 601.43 | 41.34 |
| Final | 600 | 606.59 | 53.11 |

These are two observed samples, not percentile or SLA claims. The tests demonstrate that the daemon need not wait for the provider's complete callback for this route. They do not prove all provider behavior or general hard cancellation.

Reproduce:
    swift test --filter IdentityProofTests
    python3 -B scripts/read_isolation_transport_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu
    python3 -B scripts/transport_deadline_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu
    python3 -B scripts/focus_policy_test.py .build/debug/xyzlcu-core
    python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --isolated-wait-text

## Remaining gates
Further read route isolation, scheduler/admission, sustained concurrent stress, write-side unknown outcomes, native traditional menu dispatch, release/universal rebuild, Intel runtime and signed distribution remain outstanding. No production daemon restart or stable installation replacement. No new dependencies.
