# 0.14.0-dev.8.2 remaining AX dispatch and fallback validation

Date: 2026-12-07; Apple silicon development host. Base: bc252f65db6f14efd261597683f7cb4ce685b6df.

## Implementation
- Direct AXUIElementPerformAction and AXUIElementSetAttributeValue call sites under Sources/xyzlcu now occur only in CommandDeadlineScope.swift. This is a cooperative pre-dispatch check, not an interruption of synchronous AX IPC.
- AXFallbackDisposition classifies success, operation-matching explicit unsupported/not implemented, and uncertain. Optional writes/actions throw on ambiguous outcomes; legacy focus, text, scroll, window and click routes propagate errors instead of retrying through another route. A PID input event already posted is not replayed via clipboard.
- Start/check expiry before new input pairs and drag movements. A release attempt may omit the deadline check only, still retaining existing global policy checks. A changed scope or denied input may prevent release. No real global input expiry fixture was run.
- Optional web-accessibility setup reports unavailable/uncertain or expiry while retaining an already-committed binding.
- No dependency changes, architecture rewrite, permission changes or production installation.

## Actual validation
| Suite | Pass | Skip | Fail | Notes |
| --- | ---: | ---: | ---: | --- |
| Final Debug IdentityProofTests | 138 | 0 | 0 | Includes two fallback-disposition unit tests |
| Debug transport/command/batch | 25 | 0 | 0 | Final build |
| Release transport/command/batch | 25 | 0 | 0 | Built universal pair |
| Focus first run | 13 | 1 | 1 | Border helper unavailable; retained failure |
| Final Debug focus rerun | 20 | 0 | 0 | Full suite, including border and text |
| Deadline fixture | 5 | 1 | 0 | External pointer activity |
| Bounded scroll | 7 | 1 | 0 | External pointer activity |
| Bounded press | 7 | 1 | 0 | External pointer activity |
| Bounded legacy AX | 7 | 1 | 0 | External pointer activity |
| 20-client stress | 41 | 1 | 0 | External pointer activity |

The deadline/scroll/press/legacy/stress fixtures were run on the behavioral patch before factoring the equivalent classifier into its separately unit-tested enum. The final Debug build repeated focus and transport; the CLI/MCP focus policy script passed on Debug and Release. Counts from repeated suites are not unique test counts. First-run border failure is not established as an external-only failure.

Stress settings: 20 clients, 8 concurrent slots, 3 claim rounds, 10 write rounds. 60 claims, 54 refused, 40 independently verified writes across two owned application processes/four windows, 61 typed busy denials, 20/20 test namespace cleanup. Stress phase 6.96 s. Focus start P95 146.24 ms; set-text P95 210.64 ms; status P95 59.11 ms; stop P95 21.06 ms. These samples include contention and startup, not an SLA. Real disposable async timeout test observed AX -25204 at 255.02 ms for 250 ms configured; later recipient effect was independently observed once and repeat blocked.

Release build: ./build.sh without --install; optimized arm64/x86_64 pair placed in repository build/ only. lipo verified both architectures; codesign --verify --strict passed for both local ad-hoc signatures; both version commands returned 0.14.0-dev.8.2. Existing BoundedLegacyAX.swift:85 cast-to-optional warning emitted by both architecture builds. No Intel runtime, Developer ID/notarization, or public release validation.

## Remaining release gates
Synchronous AX IPC can outlive a deadline. Remaining observation/resource paths, hard cutoff/isolation design, scheduler, traditional application menu actual dispatch, global release behavior under expiry, long-run soak/TSan/Instruments and signed distribution still require work. Stable 0.13.0 remains the public release. Do not infer absence of earlier effects or guaranteed cancellation.
