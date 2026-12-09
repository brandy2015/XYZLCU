# XYZLCU 0.14.2-rc.6 — original source acceptance

This report records the pre-publication source test checkpoint. RC6 was subsequently published on 2026-12-09; see the [distribution verification report](RELEASE_0.14.2_RC6_DISTRIBUTION.md). The original test scope and unresolved gates below remain unchanged.

2026-12-09, M6-2 Apple silicon, Xcode 27.2 / Swift compiler 6.4.2. Base defb95b (unified RC5 and Safari Lab history). Core C and Swift versions advance together to 0.14.2-rc.6; keep the original published RC5 tag and archive, stable 0.14.1, macOS 13 minimum and the independent Safari Lab 0.1.3/native 1.1.3 unchanged.

## Root cause and scope

The old panel detachment check used an optional AXChildren helper returning an empty array on unavailable data. This could report sheet closure without positive observation. Native item open and confirmation also combined cardinality and identity from separate selection reads; a new trailing selection could be missed by zip. These are source-reviewed logic defects, not evidence that a wrong file was actually uploaded.

- Required document children, column children and selected-row/child arrays use bounded count/slice/count observations. Unavailable counts, mismatched lengths and changing counts refuse rather than establish absence. An explicitly successful zero count is distinct from unsupported/noValue/transport failure.
- Use one complete selection sample for both count and identity before dispatch. Recheck exact regular non-symlink path, selected row and enabled advertised action before confirmation. Preserve existing ownership, transaction gates, explicit routes and command deadlines.
- Original sheet detachment must be observed through required complete direct document children. Unknown post-dispatch observations explicitly report uncertainty and preserve typed deadline/scope errors. No automatic replay or global input fallback. Confirmation and native open both report acceptanceVerified=false and uploadVerified=false; the receiving app's independent result remains the authority.
- The native fixture accepts XYZLCU_QA_FILE_PANEL_VIEW=any|outline|column. A required view mismatch fails before any selection. Add an independent empty-panel cancellation callback check.

The observations are not atomic across AX IPC or filesystem operations. Count equality does not prove unchanged identities throughout the interval; a synchronous provider call may still exceed a cooperative deadline. No general proof of ABA resistance, complete thread safety or atomic file ownership is claimed.

## Actual validation

| Check | Result |
| --- | --- |
| SwiftPM Debug XCTest | 177/177, including two new deterministic snapshot/selection tests |
| Debug owned native ListView fixture | 15/15 |
| Universal Release client/core | arm64 + x86_64; both strict ad-hoc signature checks passed |
| Release owned native ListView fixture | 15/15 |
| Required ColumnView gate | Expected coverage refusal: observed ListView; 5 setup checks passed, 1 coverage failure, no selection dispatched |
| Release core selftest | 110/110 (13 screenshot regression checks included) |
| CLI/MCP and identity checks | 68 structured assertions; policy denial and MCP doctor passed |
| Private transport/command deadline regression | 25/25 |
| Disposable scheduler metadata backup | Passed, no live scheduler state modified |

Both native ListView runs independently verified selection, wrong-file refusal, two exact disposable PNG acceptance callbacks and a cancellation with no accepted files. No production files or websites were operated on. The native multi-column and explicit item-open path remains unverified on RC6; the required ColumnView run is not counted as a native ColumnView pass. Deterministic tests exercise malformed/incomplete evidence, not real provider fault injection. Existing compiler warnings are retained.

Logs and isolated binaries on M6-2: /tmp/XYZLCU-RC6-20261209.91cHe5 (temporary). No system installation, release upload, new tag, live Safari extension enablement, permission change, Intel runtime, notarization or long-duration scheduler test. The prior multiline WebKit failures and live Safari transport gate are unchanged. Do not promote to stable before these acceptance gates are reviewed.
