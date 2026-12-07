# XYZLCU 0.14.2-rc.2 focused release acceptance

2026-12-07; Apple silicon MBP; baseline afaeecb. macOS 13 deployment target unchanged. This is a pre-release, not stable 0.14.2.

## Changes

- Check Accessibility at startup and again at status, admission, resume and dequeue, and before batch execution. A missing grant pauses or refuses new work. This is a point-in-time check, not a promise that an authorization cannot change during an AX action. No TCC modification.
- Explicit `scheduler_client.py suspend` stops a checkpointed service after the active batch completes, preserving waiting metadata. Volatile service refuses suspend. Restart requires exact reattachment and manual resume. Ordinary stop intentionally discards waiting work. A failed discard publication returns CHECKPOINT_FAILED rather than claiming success.
- Offline scheduler_state_backup.py audit and optional --backup NEW_DIRECTORY. Cooperating scheduler/service and control locks, private bounded record reads, exclusive destination creation, SHA-256 manifest, no deletion or conversion. Journal validation checks its envelope and identity, not full Swift semantics. A backup without a completed manifest is incomplete. This is not downgrade migration or a restore tool.
- Bound Objective-C autoreleased objects per accepted socket connection. No new dependency or permission.

## Final measured results

Both final universal binaries contain arm64 and x86_64 slices, strict ad-hoc signature checks passed, version strings match, no compiler warning printed in build log.
- 159 Swift unit tests (Debug), 37 native scheduler checks (Release), all passed; no skips in these final runs.
- Release selftest 110 and 68 structured assertions, 25 transport and 25 isolation-routing checks passed. Focus policy, installer and backup tests passed.
- Actual signed installed 0.14.1 pair upgraded to RC2, rolled back and upgraded again in an isolated prefix.
- Release disposable GUI-domain launchd lifecycle passed: matching PID, socket readiness, absent AX permission and refused submission/resume, graceful stop and removal. Real background AX actions not verified.
- Earlier RC2 Release run failed the fixture frontmost-app prerequisite before scheduler operations; final independent run passed. Backup fixture first failed comparing unresolved and canonical temporary paths; corrected and retested. Earlier Debug runs had external pointer skips. Previous RC1 broad 22-suite and 50-session stress evidence is separate; it was not re-executed in full for RC2.

## Connection-only soak

| Run | Duration | Clients | Requests | Initial RSS KiB | Final RSS KiB | P95 ms | FD start/end |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| Debug before autoreleasepool | 45.09 s | 4 | 2465 | 12928 | 24128 | 48.46 | 5/5 |
| Debug after autoreleasepool | 45.10 s | 4 | 2251 | 12928 | 12960 | 48.30 | 5/5 |
| Final Release | 60.09 s | 4 | 2865 | 12704 | 12736 | 46.09 | 5/5 |

Final Release peak observed RSS 12736 KiB, peak sampled FD count 6, max request latency 51.78 ms, zero request failures. Status requests only; no AX jobs submitted during soak. Not an hours-long soak or proof of leak freedom. Debug before/after samples suggest the pool substantially reduces growth under this workload.

## Remaining gates

Full persisted payload design and reverse migration remain unimplemented. Real installed-path launchd AX authorization and native operations, multi-hour soak, broader RC2 GUI rerun, Intel runtime and notarization outstanding. No production registration or installation. Stable 0.14.1 remains installed. No automatic replay, permission changes or platform restriction bypass.
