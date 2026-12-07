# 0.14.2-dev.1 queue control and service lifecycle

2026-12-07; MBP Apple silicon; base 00a53b5011ff752f52f130242b6953c89254ba26.

## Queue control

The service client adds pause, resume, and cancel-queued BATCH_ID. Pause atomically blocks both admission and dequeue; the active/dequeued batch is unaffected. Resume reopens admission and dequeue subject to existing permission and binding checks. Selective cancellation is serialized with dequeue and is idempotent for previously cancelled entries. A dequeued or unknown ID returns NOT_QUEUED. Cancelled/discarded IDs remain reserved for the current service lifetime. The bounded status snapshot includes accepted IDs and their recorded states, service PID/UUID, pause/stopping state, and Accessibility-at-start flag. No persistent pending queue, automatic replay or process interruption.

The installer takes the owned private scheduler.sock.lock and scheduler.lock before modifying the default pair or restoring its previous version. Acquisition is nonblocking and partial acquisition is released on failure. This protects cooperating schedulers and services, including inherited batch leases, not every arbitrary old executable or unrelated CLI action. Custom test/install prefixes do not acquire these production locks.

## Explicit user-session lifecycle

scripts/scheduler_launchagent.py register/start/status/unregister manages a dedicated job in the current gui/UID domain using the stable paired-install core path. Registration requires a signed numeric stable 0.14.2 or newer; the currently installed 0.14.1 is intentionally refused. The manifest lives under the private state directory, not a login-startup directory. RunAtLoad=false, KeepAlive=false, AbandonProcessGroup=true. No forced restart, no automatic login start, no changes to system privacy authorization. Unregister requires service and batch lease availability; normally stop via scheduler_client.py stop first. Read-only readiness checks validate PID and service metadata; a missing AX grant returns exit 4 rather than claiming a usable service. Accessibility-at-start is a snapshot, not ongoing proof of authorization. Restart normally after permission changes. A failed startup does not authorize retry of a task.

## Actual validation

- 157/157 Swift unit tests.
- 33 scheduler native fixture passes, one external pointer check skipped, zero failures in the final run. Actual pause/resume, selective cancellation, duplicate refusal, active worker completion and unchanged target on cancellation passed.
- Installer regression and new service/batch lock acquisition/refusal/release checks passed. Installed 0.14.1 rejected by new lifecycle helper.
- 110 core selftest, 68 structured assertions, 25 transport and 25 isolation-routing checks passed. Focus policy passed.
- Two initial launchd test jobs registered and kickstarted from a Documents checkout but did not reach socket readiness within eight seconds. One was observed running in launchctl. Exact cause not established.
- Two subsequent disposable GUI-domain launchd jobs ran the same signed Debug binary from private temporary directories under ~/.xyzlcu. Both registered without auto-start, responded after explicit kickstart, reported matching PID and service identity, refused submission because AX access was absent, stopped normally and were removed. The last run additionally refused an incorrect PID in the readiness probe. No real AX action was performed through launchd. No TCC or login-item changes; disposable manifests and test socket were confirmed absent after cleanup.

No Release rebuild, production registration or installation. Stable 0.14.1 remains installed. Real installed-path AX operation, durable cross-batch queue, complete migration, extended pressure and release acceptance remain outstanding.
