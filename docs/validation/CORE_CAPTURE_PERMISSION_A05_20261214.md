# A05 — Core screen-capture permission revocation guard — 2026-12-14

Development-only Core/Client 0.15.0-dev.1. M4 isolated QA worktree, base 2879b1d40c5373054cc73a5c8ce1afb16423f96a. Independent Agent Probe v5 is unchanged. Existing 0.14.3 installations, system permissions and production sessions were not changed.

## Implementation

- Remove the daemon's 30-second positive screen-recording permission cache. Use fresh public Core Graphics preflight observations at capture boundaries.
- Add a request-local terminal refusal state and observation epoch. A detected denial invalidates older in-flight requests; renewed permission requires a new request, not a replay of the refused request. The epoch is not an OS authorization token.
- On observed denial, stop accepting retained stream frames, request asynchronous stream teardown, discard cached content, prewarm keys and diff baselines. The existing two-second stream reaper checks permission while retained state exists.
- Check permission before ScreenCaptureKit acquisition, after asynchronous results, before capture fallback and output; refuse fallback after observed revocation. Legacy macOS 13 window-stream route remains scoped. The reviewed identity capture route retains its existing distinct checks.
- Preserve the existing command/run-loop ownership and callback frame-state locking. No permission requests, new IPC service, new dependencies or new GUI privileges.
- Version the changed development Core/Client separately from v0.14.3. Source baseline verification recognizes dev versions without expanding accepted release-tag/archive versions.

## Final actual verification

| Check | Result |
| --- | --- |
| XCTest | 198 passed, 0 failed, including 6 new deterministic permission/epoch tests |
| Universal Core/Client build | arm64 and x86_64 in both executables |
| Strict local ad-hoc signatures | Passed |
| Installed pair in isolated build directory | Core and Client both 0.15.0-dev.1 |
| Core selftest | 110 passed, including 13 screenshot regression checks |
| Structured identity/consumer protocol | 68 assertions passed |
| MCP doctor | Passed |
| Transport | 25 passed |

Initial full build and tests passed; a literal interpolation error in the refusal message was found in code review and corrected. The final XCTest, universal build, signatures, versions, core selftest and transport tests all passed again.

## Remaining gates

A05 is partially implemented, not closed. The new tests inject deterministic observations; they do not toggle actual system permissions. The process's OS preflight may differ from independent Agent attribution. A revoke/regrant entirely between observations is not detectable by this model; already published output cannot be recalled, and asynchronous OS stream teardown is not instantaneous. Real partial revocation, actual capture under separately authorized Agent identity, visible UI, IPC, performance and Intel/minimum-OS runtime remain unverified. A01–A11 and historical acceptance gates remain tracked in codex.md and todolist.md. No distribution or installed upgrade is claimed.

Public Apple API references:
- https://developer.apple.com/documentation/coregraphics/cgpreflightscreencaptureaccess()
- https://developer.apple.com/documentation/screencapturekit/scstream/stopcapture(completionhandler:)

Local evidence: ~/Developer/XYZLCU-A05-QA.kMn5Kl/final-swift-test.log, final-build.log, final-selftest.log, final-transport.log. Final build is in the QA worktree's build directory only.
