# XYZLCU 0.14.2-rc.3 acceptance

2026-12-07, Apple silicon MBP; baseline f286d7b. Candidate, not stable.

## Changes

Normal SIGTERM/SIGINT/SIGHUP handled by the scheduler service now preserve checkpointed waiting metadata, while explicit stop retains its discard semantics. Active/dequeued work remains governed by original leases and deadline; no automatic replay. Real fixture tested SIGTERM with a paused queue and completed active batch, then explicit recovery.

Offline scheduler_state_backup.py --verify independently enumerates supported private metadata and compares exact record set, SHA-256, sizes and checkpoint summaries with the bounded manifest. No path supplied by the manifest is opened. It is read-only, not authenticated verification, restoration or reverse migration. Tests verify changed content, missing record and path traversal refusal. See [recovery guide](../SCHEDULER_RECOVERY_GUIDE.md).

## Actual acceptance

Universal arm64/x86_64 pair built with matching RC3 versions; strict ad-hoc signatures verified. No compiler warnings printed in build log. 159 Debug unit tests, 110 Release core selftest checks, 68 structured assertions, 25 transport and 25 isolation-routing checks passed. Installer, backup, focus policy, MCP config and framing (1000 ordered pings) passed. Actual isolated stable 0.14.1 -> RC3 -> 0.14.1 -> RC3 pair verified with both version strings and signatures.

Initial Release scheduler fixture aborted on frontmost-app change (2 pass, 1 fail); independent rerun 38/38 passed. Table uses rerun rather than double-counting initial failure. External desktop skips remain unverified.

| GUI suite | Pass | Skip | Fail |
| --- | ---: | ---: | ---: |
| agent-sessions | 33 | 0 | 0 |
| agent-stress | 42 | 0 | 0 |
| bounded-async-path | 5 | 0 | 0 |
| bounded-deep-search | 8 | 1 | 0 |
| bounded-legacy-ax | 7 | 1 | 0 |
| bounded-legacy-menu | 8 | 1 | 0 |
| bounded-observe | 9 | 0 | 0 |
| bounded-popup-search | 5 | 1 | 0 |
| bounded-press-search | 8 | 0 | 0 |
| bounded-scroll-search | 8 | 0 | 0 |
| command-deadline | 6 | 0 | 0 |
| diff-retry | 6 | 0 | 0 |
| file-panel | 12 | 0 | 0 |
| focus-reads | 8 | 2 | 0 |
| focus | 20 | 0 | 0 |
| isolated-wait-text | 14 | 1 | 0 |
| lock-capture | 9 | 0 | 0 |
| popup-selection | 7 | 0 | 0 |
| range-controls | 11 | 0 | 0 |
| scheduler-rerun | 38 | 0 | 0 |
| table-rows | 15 | 0 | 0 |
| web-controls | 12 | 0 | 0 |

Total: 291 passed, 7 skipped, zero failures in the selected final runs. 50-client stress passed 42 checks, including application lease cleanup. Measured set-text P95 257.32 ms, max 285.2 ms (75 samples, includes contention and readback). Real disposable launchd GUI-domain lifecycle passed; Accessibility-at-start and current Accessibility both false; submission refused, no actual background AX action.

## Connection soak

120.18 seconds, four clients, 5573 status-only requests, no failed requests. Initial RSS 12544 KiB, final and peak 12672 KiB (+128 KiB). FD count initially/finally 5, peak sampled 6. P95 47.14 ms, max 112.21 ms. No AX tasks submitted. Not a multi-hour soak.

## Remaining

No full plan payload persistence or reverse migration; preserve metadata-only contract. Production launchd AX authorization and real operation, hours-long mixed-workload soak, Intel hardware and notarization remain unverified. No production registration or install. Do not claim stable 0.14.2.
