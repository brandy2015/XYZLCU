# XYZLCU 0.14.2-rc.7 — scheduler checkpoint transition acceptance

2026-12-09, M6-2 (Apple silicon). Base 6342d40, published RC6. Core C and Swift versions advance together. macOS 13 deployment baseline, schema 1 checkpoint format, stable 0.14.1, and independent Safari Lab 0.1.3/native 1.1.3 remain unchanged.

## Reliability changes

The prior checkpoint editor appended or overwrote state without validating each transition, and silently ignored an unknown task ID. Although the persisted record underwent structural validation, an otherwise valid terminal-to-queued rewrite was not rejected by that check. This is a source-reviewed invariant gap, not evidence of observed unintended execution in RC6.

- Validate each append/transition against the previous and proposed valid snapshots. Reject unknown IDs, duplicate admissions, illegal transitions, invalid records and excess capacity without committing an edit.
- Preserve order, IDs and normalized plan digests of existing rows; disallow removal/reordering/replacement and terminal/uncertain requeue. A new admission is a single appended queued entry, not a rewrite of previous entries.
- Legal queued transitions are awaiting_payload, dequeued, not_started_cancelled and not_started_discarded. Awaiting payload may become queued only through existing explicit reattachment or be cancelled/discarded. Dequeued may become completed, failed_or_uncertain, batch_error, queue_deadline or outcome_uncertain_interrupted.
- The checkpoint store independently checks successor validity before publishing. The service handles refused edits like publication failures: stop further admission/dequeue and preserve uncertainty. Multi-entry discard commits only when every edit succeeds. Check pin/task count before constructing the digest.
- Preserve existing service locks, exact reattachment digest/binding checks, leases, schema, explicit recovery, and no-replay semantics. Existing public snapshot values are still mutable for decoding/validation; the persistence boundary checks the successor rather than assuming callers cannot mutate them.

## Actual acceptance

| Check | Result |
| --- | --- |
| SwiftPM Debug XCTest | 181/181, no failures |
| Native scheduler Debug fixture | 38/38, no skips |
| Native scheduler Release fixture | 38/38, no skips |
| Universal Release | Both binaries arm64 + x86_64; strict ad-hoc signature verification and RC7 version checks passed |
| Core Release selftest | 110/110 including 13 screenshot regression checks |
| Structured identity/consumer protocol | 68 assertions; MCP doctor passed |
| Transport/command deadline | 25/25 |
| Disposable metadata backup | Passed |
| Isolated installer and rollback | Passed |

Native scheduler fixtures exercise service crash recovery, exact payload reattachment, FIFO resume, cancellation, suspend, signal shutdown, admission, transport framing and malformed checkpoint refusal using owned disposable work. Deterministic unit tests exercise terminal/uncertain requeue, missing IDs, capacity, row removal/reordering/digest changes and recovery. They do not establish crash-proof power-loss durability or protection against external same-account edits of the checkpoint file. The source schema remains unchanged; no user checkpoint migration performed.

Evidence directory (temporary, on M6-2): /tmp/XYZLCU-RC7-20261209.bghZBY. The independent Safari Lab, file-panel implementation, package manifest, build script and paired installer sources were not changed. No live production scheduler task, installed executable or OS permission was modified. Full native ColumnView, Safari multiline editing/live transport, launchd AX, hours-long mixed-workload acceptance, Intel hardware runtime and notarization remain outstanding. This is suitable only for opt-in pre-release consideration, not stable promotion.
