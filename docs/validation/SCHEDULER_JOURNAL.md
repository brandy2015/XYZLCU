# 0.14.0-dev.12 scheduler metadata journal

Date: 2026-12-07. Apple silicon MBP. Base 79a9378cbdc422a9bad57f122908ff84cb566372.

## Scope and commands

Optional batch_id (1...24 lowercase ASCII letters/digits/hyphen/underscore, starting with letter/digit) enables history for a schedule plan. Existing plans without batch_id remain non-journaled. Valid named focus bindings and all existing scheduler policies are still required.

    {"batch_id":"example-1","slots":2,"timeout_ms":5000,"tasks":[{"id":"read","session":"agent-a","argv":["value","--id","field-id"]}]}

    xyzlcu schedule < plan.json
    xyzlcu schedule-status example-1
    xyzlcu schedule-history
    xyzlcu schedule-recover example-1

All four commands execute in the local supervisor core, not in the shared daemon. Status is a recorded snapshot, not verified liveness.

## Implementation and limits

- The scheduler lease serializes journal writers and recovery. Before any child launches, publish a queued metadata snapshot; publish dispatch_intent before spawn, running after successful spawn, and terminal states on result/timeout/failure. Journal publication failure stops additional admission. A crash between intent and spawn/result publication remains uncertain.
- Private files under ~/.xyzlcu/scheduler-history, mode 0600 and owned private directories. Reuse existing bounded atomic publication helper; rename is atomic with respect to process crashes/readers, not guaranteed durable after sudden power loss. Read records through bounded no-follow regular-file opens, validate schema, task IDs, states and basic process/window metadata. Same-account records are not a security boundary against hostile same-account processes.
- Metadata only: batch/task/session IDs, command verb, target/window IDs, supervisor/worker PID, state, timestamps (Foundation Codable Date numeric seconds relative to 2001-01-01), phase. No raw argv, input text, credential, AX values or output payload. ID names are user-supplied metadata; do not put secrets in them.
- Maximum 128 history records, directory enumeration bounded to 256 non-dot entries and 64 KiB per record. Reject duplicate ID/full history rather than deleting records. No built-in history prune/archive yet.
- Recovery obtains the original scheduler lease; active supervisor/child lease blocks it. When the lease is available, recover an active record by marking queued tasks not_started_interrupted, dispatch_intent/running tasks outcome_uncertain_interrupted; preserve terminal states. No replay, process signaling or forced transaction release. Repeated recovery preserves the recovered record. A finished batch may contain uncertain deadline states; recovery never asserts those actions did not execute.
- No live process identity/liveness guarantee from a journal PID. No persistent service, event stream, automatic resume or durable task payload. Deduplication covers only journaled batch IDs retained on disk, not all writes or other clients.

## Actual validation

Final Debug:
| Suite | Pass | Skip | Fail |
| --- | ---: | ---: | ---: |
| IdentityProofTests | 152 | 0 | 0 |
| Transport/command/batch | 25 | 0 | 0 |
| Isolation routing | 25 | 0 | 0 |
| Scheduler native fixture | 21 | 0 | 0 |
| Named-session regression | 33 | 0 | 0 |
| Isolated native read fixture | 15 | 0 | 0 |

CLI/MCP focus policy also passed. Total counted checks 271. Native fixture verified private 0600 metadata file, omission of input text, completed-state/history queries, duplicate batch refusal before write, active status during a stalled read, recovery refusal with live supervisor or inherited child lease, real termination of the disposable supervisor only, and conservative recovery after actual child exit without replay or queued write. Recovery is idempotent at the record level. Tests remove only their unique disposable journal files. No target app or AX worker was terminated by the new recovery path. Unit tests exercise valid/invalid records, batch IDs and recovery classification. Final adaptive regression recorded 753 ms backpressure, 1 to 2 slots; existing stall regression 826.81 ms for 800 ms budget.

Reproduce:
    swift test --filter IdentityProofTests
    python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --scheduler
    python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --agent-sessions
    python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --isolated-wait-text
    python3 -B scripts/transport_deadline_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu
    python3 -B scripts/read_isolation_transport_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu
    python3 -B scripts/focus_policy_test.py .build/debug/xyzlcu-core

## Remaining gates

Full filesystem failure/capacity and power-loss tests, history lifecycle, resident scheduling, verified liveness monitoring, live memory pressure, wider command coverage, traditional menu acceptance, long-duration stress and universal Release / Intel runtime / signed distribution remain outstanding. No dependency or deployment target change. Stable 0.13.0 unchanged; no production daemon restart.
