# 0.14.2-rc.4 development acceptance: mixed scheduler and launchd AX

2026-12-07, Apple silicon MBP; base 2eee903. Debug candidate, not a stable release.

## New acceptance harness

Two owned AppKit fixtures, two PIDs, separate exact focus bindings. Each batch submits two exact AX text replacements and two dependent same-PID value reads. The test independently refreshes the two fixture providers, checks written text, verifies no fixture activation and confirms journal identity and terminal state. Two additional clients query service status concurrently. The duration is configurable from 10 to 3600 seconds, with at most 100 submitted batches in a single run to stay inside the service and journal capacity. Longer or denser workload is not implied by the duration option. Requires Python 3.11+ for file_digest in the launchd fixture. No new package dependencies.

    XYZLCU_QA_MIXED_SECONDS=60 python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --scheduler-mixed

The optional launchd suite uses a byte-identical, strictly signature-verified core in an explicit private QA path. It registers a uniquely named disposable GUI job, checks PID and readiness, refuses to submit any AX task without the actual service's grant, and cleans up its own job and leases. A permission skip is not an AX success.

    XYZLCU_QA_LAUNCHD_CORE="$HOME/.xyzlcu/qa-0142-rc4-debug/xyzlcu-core" python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --scheduler-launchd-ax

The private QA binary was staged and signature-checked, not authorized or registered. The actual RC4 launchd test has not run. User may review this exact executable in System Settings > Privacy & Security > Accessibility, and authorize only if desired. A separate Release build/identity may require its own review. No TCC edits.

## Production changes

Bound autoreleasepool to each service batch. On unsuccessful scheduler execution emit bounded metadata-only stderr diagnostics with task IDs, states, numeric exit codes and restricted policy codes. No raw plan, target value, title or arbitrary error message. No automatic retry. The new failure diagnostic path is not independently fault-injection tested. Test cleanup reports nonzero service exit without replacing an existing failure assertion. Initial compile failed because err referred to Darwin's incompatible signature; switched to explicit stderr, then compiled successfully.

## Actual results

- RC3 10.07 seconds: 10 batches, 40 AX tasks (20 writes and 20 reads), 162 observer queries; nine checks passed. RSS 12288 -> 15744 KiB, FDs 5 -> 5.
- RC3 launchd first fixture launch aborted on frontmost change. Rerun: eight passes, one permission skip, zero fails. Background AX authorization absent; no task submitted.
- RC3 intended 90-second run stopped during its fourth batch. First three batches completed; fourth had two completed writes, one completed read and one failed_or_uncertain read. Original reason obscured by cleanup assertion. Four uniquely owned journal records remain for diagnosis; no automatic replay. Exact failure cause not established.
- Final RC4 Debug: 159 Swift unit tests passed. Existing scheduler regression 37 passed, one external observation skipped, zero failures.
- RC4 Debug mixed: 60.06 seconds, 60 batches, 240 AX tasks (120 writes, 120 reads), 954 observer status queries, nine checks passed, zero skips/failures. Max end-to-end batch 553.39 ms, initial RSS 12640 KiB, final/peak 16304 KiB, FDs 5 -> 5. This is not evidence of a multi-hour soak or a proven fix for the earlier AX read failure.

No final RC4 universal Release build, release publication or production installation. Stable 0.14.1 remains installed. RC3 prerelease remains the latest published candidate. Background actual AX, long-duration mixed acceptance, complete payload persistence and reverse migration remain open.
