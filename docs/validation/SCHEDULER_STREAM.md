# 0.14.1-dev.3 local scheduler stream

2026-12-07; Apple silicon MBP; base 27e9fda1c4055828df23d11deb395e9432a014a2.

## Interface
Run `xyzlcu schedule-serve` in a local process without XYZLCU_SESSION. Write one existing schedule plan JSON object with a unique batch_id per newline. Drain stdout continuously. Each output line is a JSON event (ready, accepted, rejected, starting, result, batch_error, not_started, stopped). Example plan shape (requires an existing named focus binding):
    {"batch_id":"example-read","slots":1,"timeout_ms":5000,"tasks":[{"id":"read","session":"agent-a","argv":["value","--id","field-id"]}]}

The input reader is independent of the main-thread scheduler execution; it snapshots private named-session records without GUI calls. Queue limit eight waiting batches, one active batch, at most 128 accepted IDs per stream, 256 KiB per input line, 120-second queue-age check at dequeue. Pending plans are in memory, not durable; accepted is not a journal reservation or dispatch guarantee. At execution all bindings are verified again against the pinned focus UUID, target PID, window ID and process birth, using the existing scheduler preflight and inherited lease. Old or duplicate journal IDs are refused at execution, not reserved on acceptance. Batch FIFO is local to one stream, not a global order across independent processes. Other direct scheduler users remain subject to the existing lease. No overlapping active batches within this stream.

Clean EOF drains accepted batches. Malformed complete plans are rejected; oversized or unterminated lines halt pending dispatch. A batch removed for execution may finish even if the input stream subsequently fails; no target, child or transaction is forcibly terminated. A nonzero batch result or execution error stops subsequent queued batches; no auto-replay. Queue expiry prevents launch of that expired batch. Output is serialized, but a consumer that stops draining stdout can block the supervisor, and synchronous filesystem calls/preflight are not hard deadline bounded. No automatic background launch, launchd registration, persistent or multi-client queue. The dev.2 cancellation command applies to the active journaled batch, not yet-admitted/queued stream batches. No additional automation capabilities or permissions.

## Actual Debug validation
| Suite | Pass | Skip | Fail |
| --- | ---: | ---: | ---: |
| IdentityProofTests | 156 | 0 | 0 |
| Scheduler native fixture | 30 | 0 | 0 |
| Named sessions | 33 | 0 | 0 |
| Isolated reads | 15 | 0 | 0 |
| Transport and isolation routing | 50 | 0 | 0 |
| Core selftest | 110 | 0 | 0 |
| Structured identity assertions | 68 | 0 | 0 |

462 counted checks passed; focus policy also passed. Native stream test holds an owned provider, admits exactly eight waiting plans, refuses duplicate and overflow, drains all nine accepted batches in FIFO order and confirms final target value. A second test rebinds an owned named session while queued: the stale plan is refused before any child dispatch and its successor is not started. Protocol test refuses oversized and incomplete lines. Unit tests cover exact byte budget and poison-after-overflow behavior. Previous scheduler, lease, journal, cancellation and archive tests also passed. Disposable fixture metadata is cleaned after tests. No production records or stable installation changed.

## Remaining
Independent service lifecycle, multi-client admission and queue cancellation, persistent queue tradeoffs, bounded stdout/backpressure, mixed-version protection, sustained stress, authorized interaction reliability, Release acceptance. No new dependencies or deployment target change.
