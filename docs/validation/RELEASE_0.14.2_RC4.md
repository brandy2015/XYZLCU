# XYZLCU 0.14.2-rc.4 focused Release acceptance

2026-12-07, Apple silicon MBP. Candidate binary source a007830. This is a pre-release, not a stable installation.

## Actual build and checks

- Universal arm64/x86_64 pair built with matching RC4 versions; strict ad-hoc signatures verified. Minimum macOS 13 unchanged. No new dependencies.
- Prior RC4 Debug 159/159 unit tests and 60-second native mixed acceptance, documented in RELEASE_0.14.2_RC4_MIXED.md.
- Final RC4 Release: 110 core selftest checks, 68 structured assertions, 25 transport and 25 isolation routing checks; installer, backup and focus policy passed. Scheduler 37 passed, one external observation skipped, zero failed.
- Actual signed 0.14.1 pair upgraded to RC4, rolled back, and upgraded again in isolated prefix; both executable versions and signatures verified. Not live-state reverse migration.

## Native mixed workload

Two owned native fixture processes, exact named bindings, two writes and two reads per batch, independent provider readback, two concurrent status observers. No fixture activation, no global input.

| Metric | Measured |
| --- | ---: |
| Duration | 120.05 s |
| Batches | 100 |
| AX tasks | 400 |
| Writes | 200 |
| Reads | 200 |
| Status queries | 1895 |
| Maximum batch latency | 639.86 ms |
| Initial RSS | 12304 KiB |
| Final/peak RSS | 16048 KiB |
| FD start/end | 5/5 |

Eight fixture checks passed, one external pointer observation skipped, zero failures. Prior RC3 read failure did not recur in this run; root cause remains unresolved. The 100-batch bound limits the workload. Two minutes is not a multi-hour soak, or proof of leak freedom.

## Background AX and outstanding gates

Actual RC4 Debug launchd suite: seven checks passed, two skipped, zero failed. The service lacked Accessibility authorization and no AX task was submitted. The other skip was an external pointer observation. No TCC change or production registration. The existing private QA executable remains available for user-reviewed authorization. Actual production-path Release launchd AX has not been validated.

Full RC4 broad 22-suite GUI rerun, multi-hour mixed soak, complete payload persistence/reverse migration, Intel hardware runtime and notarization remain outstanding. Previous RC3 broad regression is separate evidence. Stable 0.14.1 remains installed; this release must not be represented as stable 0.14.2.
