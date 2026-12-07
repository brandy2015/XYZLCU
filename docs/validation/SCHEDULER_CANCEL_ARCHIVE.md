# 0.14.1-dev.2 scheduler cancellation and archive

2026-12-07; Apple silicon MBP; base 027728deed23e489ecf8ce61551cd822f7743dca.

## Contract
Local commands:
    xyzlcu schedule-cancel BATCH_ID
    xyzlcu schedule-archive BATCH_ID
    xyzlcu schedule-archive-history

Cancellation is restricted to journaled batches explicitly supporting it. A private 0600 control lock serializes cancellation request publication and persisted dispatch intent. A request prevents later intents in that batch; a committed intent may still spawn or complete. The supervisor marks remaining queued tasks not_started_cancelled when observed. Deadline, failure or crash may leave other terminal or uncertain classifications. Cancellation request acknowledgment is not a guarantee of process exit or business outcome; active workers retain all existing leases. No automatic replay. Record transitions merge current on-disk state under the control lock, and failure stops further dispatch.

Archive requires exclusive scheduler admission and a non-active record. An exclusive rename moves the existing metadata inode without overwriting. Status/watch read current or archived records under the control lock. The new scheduler refuses IDs in either directory. Each directory has a 128-record cap; no automatic deletion or unlimited retention. History queries are not a transactional snapshot across both directories. Archive is process-crash atomic, not a guaranteed power-loss durability protocol.

Old records without cancellation metadata remain readable. Older executables cannot interpret the new cancelled state or enforce archive deduplication. Do not mix scheduler writers across versions or roll back a populated archive without migration. Existing stable installation and production records were not modified; tests use unique owned disposable IDs and clean only their own records. No dependencies or deployment target changes.

## Actual Debug validation
| Suite | Pass | Skip | Fail |
| --- | ---: | ---: | ---: |
| IdentityProofTests | 154 | 0 | 0 |
| Scheduler GUI | 27 | 0 | 0 |
| Named sessions | 32 | 1 | 0 |
| Isolated reads | 15 | 0 | 0 |
| Transport and routing | 50 | 0 | 0 |
| Core selftest | 110 | 0 | 0 |
| Structured identity assertions | 68 | 0 | 0 |

Focus policy also passed. Total counted passes 456. Native cancellation fixture pauses a real provider with two queued writes to distinct targets, confirms cancellation while the reader remains running, then releases the provider and independently reads back unchanged target text. Repeated requests preserve the timestamp; late terminal requests refuse. Archive test compares bytes, queries history/status/watch, and refuses duplicate ID before writing. Existing stalled-worker, DAG, adaptive and supervisor-crash tests passed. The skipped pointer check observed external pointer activity. Selftest also observed pointer contention but passed. No actual memory pressure or capacity saturation was induced.

Remaining: full capacity and crash-boundary fault injection, downgrade/upgrade migration policy, resident scheduling, cross-batch queue, authorized interaction reliability, Release and extended resource validation. No Release rebuild or installation.
