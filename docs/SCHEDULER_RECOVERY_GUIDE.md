# Scheduler recovery and upgrade guide (0.14.2 candidate)

## Queue recovery

Explicitly start a checkpointed service:

    xyzlcu schedule-service --checkpoint local-work

Use the bundled Python client to inspect state, submit an existing plan, or pause admission. The plan must use an existing named focus binding and a unique batch ID. Keep the original plan securely at the client; the service retains only metadata and normalized plan/binding digests, not plaintext or encrypted plan payloads.

    python3 scheduler_client.py status
    python3 scheduler_client.py submit plan.json
    python3 scheduler_client.py pause
    python3 scheduler_client.py suspend

Suspend lets already-dequeued work finish under its existing deadline and retains waiting metadata. RC3 also preserves checkpointed waiting metadata on SIGTERM, SIGINT or SIGHUP, if the service handles the signal normally. Explicit stop discards waiting entries. Forced termination or power loss is not equivalent to a graceful signal. No worker lease is forcibly released.

Restart with the same checkpoint name. Inspect status. Reattach the exact original waiting plans and matching named focus bindings, or cancel unwanted waiting entries:

    python3 scheduler_client.py reattach plan.json
    python3 scheduler_client.py cancel-queued BATCH_ID
    python3 scheduler_client.py resume

Resume is explicit and refuses missing payloads. Never reattach a dequeued or uncertain batch, or use a new ID to blindly replay it. Reconcile its effect independently in the target application. Process/window identities may have changed after reboot, in which case the prior plan is refused.

## Backup and compatibility

Stop or suspend the service normally; wait for active and inherited worker leases to be released. From the extracted candidate directory:

    python3 scheduler_state_backup.py
    python3 scheduler_state_backup.py --backup "$HOME/XYZLCU-SchedulerBackup"
    python3 scheduler_state_backup.py --verify "$HOME/XYZLCU-SchedulerBackup"

The destination must be a new private directory outside the live scheduler state. Verification independently enumerates recognized metadata, compares exact record sets, sizes, SHA-256 digests and checkpoint summaries; it never opens paths supplied by the manifest. Checksums are consistency evidence, not an authenticated signature. Keep the backup private; low-entropy plan digests may be guessable. A missing manifest indicates an incomplete backup.

This tool is not a restore or reverse-conversion command. Do not copy files over active journals, discard checkpoint files to bypass downgrade protection, or mix old and new writers. The installer refuses incompatible default-prefix stable downgrades. An isolated, empty install-prefix rollback test does not prove live metadata conversion.

## Background service permission

The launchd helper manages an explicitly registered GUI-session job without automatic startup or restart. The lifecycle probe checks Socket readiness, reported PID, and Accessibility authorization. If permission is absent, the service must not accept AX jobs. Use macOS System Settings > Privacy & Security > Accessibility to review the actual executable's grant, with explicit user authorization. Do not edit the system privacy database or substitute an unrelated executable's permission. Stop/restart normally after any permission change, and confirm status again. Real AX operation under the production launchd identity is a separate acceptance gate. The candidate is not a stable release and does not automatically register the production job.
