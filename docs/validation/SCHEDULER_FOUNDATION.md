# 0.14.0-dev.9 scheduler foundation

Date: 2026-12-07. Apple silicon MBP. Base 0e957d6e86e9fab025ff2b687976e0b661039bf3.

## Entry and plan

Run the local C client or adjacent core with schedule and a complete JSON plan on stdin. Existing named focus sessions must already be valid. No session is created or switched by the scheduler. Example for an owned test window:

    {"slots":2,"timeout_ms":5000,"tasks":[{"id":"read-1","session":"agent-a","argv":["value","--id","field-id"]},{"id":"read-2","session":"agent-b","argv":["find","--role","AXButton"]}]}

Supported routes: restricted find, value, wait-text, selector wait, exact-selector set-text using a final literal separator (e.g. ["set-text","--id","field-id","--","test"]). No press, async, clipboard, global events, arbitrary scripts, menu queries, cached references or scope bypass. All requests remain subject to named-session protections.

## Implementation
- Input max 256 KiB, 1...32 unique task IDs, 1...4 slots (default 2), 100...120000 ms execution budget (default 30000); combined child output cap 64 KiB per task. Input collection precedes the execution budget and is not independently time-bounded.
- Entire plan and existing private named focus records preflight before any launch. Parent snapshots focus UUID, target PID, process birth and window ID; child verifies binding and inherits the absolute deadline. The child environment excludes XYZLCU overrides. Existing named background-only AX policy and app/session transaction locks remain authoritative.
- Independent core child processes, nonblocking output drains, conservative per-PID FIFO including reads. Different PIDs may overlap. No retry. Nonzero/incomplete child result conservatively blocks later tasks for that PID in this batch; unrelated PID tasks can continue. Output is a JSON batch result, not a durable journal or proof of all external business effects.
- Single scheduler flock under the account's private XYZLCU directory. Children inherit a duplicate of the same lock description, holding admission after the parent exits. At batch expiry pending tasks are not started, active tasks report outcome uncertain; no signal sent and no forced app/session lock release. New scheduler batches refuse while the inherited flock remains held. Direct named clients remain subject to existing locks, not the scheduler slot cap.
- A stalled child may outlive its supervisor and block new scheduler batches until it exits. No universal cancellation, no cross-batch durable deduplication, no hard real-time guarantee, and no promise of recovery if the native provider never returns. No resident daemon integration or MCP scheduling endpoint.

## Actual validation

Final Debug:
| Suite | Pass | Skip | Fail |
| --- | ---: | ---: | ---: |
| IdentityProofTests | 144 | 0 | 0 |
| Transport/command/batch | 25 | 0 | 0 |
| Isolation routing | 25 | 0 | 0 |
| Scheduler native fixture | 13 | 0 | 0 |
| Named-session regression | 33 | 0 | 0 |
| Isolated native read fixture | 15 | 0 | 0 |

CLI/MCP focus policy passed separately. Scheduler test launches two owned AppKit applications and binds three named windows. Checks whole-plan refusal before earlier writes, same-PID FIFO and actual cross-PID overlapping worker intervals, exact target text readback, failure blocking, and independent PID progress while one provider is paused. With 800 ms budget, measured scheduler return 826.34 ms, pending same-PID write not started, original child still alive, new batch rejected SCHEDULER_BUSY. After fixture release, new batch succeeds and original target text/foreground remain unchanged. Individual timing sample, not an SLA. No actual UI mutation on non-fixture apps. Existing named-session and isolated-read regressions passed.

Reproduce:
    swift test --filter IdentityProofTests
    python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --scheduler
    python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --agent-sessions
    python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --isolated-wait-text
    python3 -B scripts/transport_deadline_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu
    python3 -B scripts/read_isolation_transport_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu
    python3 -B scripts/focus_policy_test.py .build/debug/xyzlcu-core

## Outstanding

Priority and dependency DAG, persistent submission/monitoring/recovery, adaptive resource management, more safe command routes, production soak and output-limit/stale-binding race acceptance, universal Release rebuild, Intel runtime and signed distribution. Traditional native menu dispatch remains outstanding. No dependency or deployment-target changes; stable 0.13.0 not installed/replaced or production daemon restarted.
