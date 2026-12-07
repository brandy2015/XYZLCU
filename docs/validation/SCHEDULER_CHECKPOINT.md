# 0.14.2 queue checkpoint and recovery

2026-12-07. Base 5cee454. Apple silicon MBP.

## Opt-in contract

Start the local service with `xyzlcu schedule-service --checkpoint NAME`. Use the same valid name on restart. The default service remains volatile and existing launchagent registration is unchanged. A named checkpoint is a private 0600, at-most-64-KiB, versioned JSON snapshot at ~/.xyzlcu/scheduler-queue-NAME.json. It stores up to 128 accepted batch IDs, ordered states and SHA-256 digests of normalized plans and pinned bindings; no original argv, AX results or raw input text. A hash is not encryption and low-entropy values may be guessable; do not put secrets in IDs or assume the file is a security boundary against the same account.

Checkpoint publication precedes acknowledgement and dequeue intent. A failed acknowledgement pauses the service and requires payload reattachment. A response lost after publication is never retry permission. A failed checkpoint update stops further admission/dequeue. An unsuccessful active batch halts dispatch, preserving the waiting checkpoint metadata for explicit review. Clean stop deliberately discards waiting work. Files are atomically published for process-crash consistency; power-loss durability is not guaranteed.

Recovery acquires the original batch lease while loading the checkpoint, so surviving inherited workers prevent recovery. On restart queued becomes awaiting_payload and dequeued becomes outcome_uncertain_interrupted. Terminal states remain unchanged. Nonempty restored records start paused. Reattach only with the original plan and the same focus UUID, PID, process birth and window identity:

    python3 scheduler_client.py status
    python3 scheduler_client.py reattach plan.json
    python3 scheduler_client.py resume

Resume refuses until every awaiting plan has been reattached or cancelled. Reattach in any order; original FIFO is restored. Reattachment is explicit and starts a new queue-age budget. Old dequeued or uncertain work cannot be reattached. No automatic replay, retargeting, worker termination or forced lease release. The original scheduler journal is still authoritative for dispatched batch IDs. Checkpoint reservation applies to the same named store, not unrelated direct clients or other names. This is durable queue metadata, not a self-contained durable executable-payload queue.

## Compatibility

Old journals and archive files are not rewritten. Unknown schema, malformed file, unsafe inode or invalid state is refused without replacement. New installer refuses default-prefix numeric stable downgrade below 0.14.2 if queue checkpoint files exist. No automatic deletion, conversion, or bypass for old tools. Do not mix old writers or different checkpoint namespaces for the same task. Back up private state before any manual migration. Full backward conversion, persistent payloads, and power-loss recovery remain unimplemented.

## Actual Debug validation

159 unit tests, 36 native scheduler checks, 228 protocol/core/transport checks, all passed in final runs, no skipped tests. Installer and focus policy separately passed. Native test terminates only a disposable service supervisor with an active read worker and two waiting writes; releases provider normally, waits for inherited lease, verifies uncertain classification, original FIFO after reversed reattachment, changed payload refusal, explicit resume, verified final write, duplicate refusal and private metadata with no raw test marker. Malformed/incomplete/unsupported checkpoint records refuse service startup without overwriting. Earlier run had one external pointer skip. Tests clean only uniquely named disposable records.

See release candidate report for Release and system lifecycle validation.
