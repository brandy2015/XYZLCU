# A06 — independent Agent IPC admission model — 2026-12-14

Development-only, M4 QA worktree. Base e26c0b5544c121d386ac8b26433cadd0f07f2292. This is an in-process diagnostic admission model, not an IPC transport or GUI executor. The existing Core/Client development version stays 0.15.0-dev.1; no release, production installation, new permission, listener or connection registration.

## Contract and trust boundary

- AgentIPCAdmission.swift accepts a bounded, strict JSON diagnostic envelope only: protocol, session, request, sequence, deadline_ms, operation. Maximum 4096 bytes, nesting depth 2; duplicate/unknown fields rejected. Version 1; canonical UUIDs and decimal-string counters.
- The only operations modeled are probe.version and probe.status. Neither arbitrary commands nor target selectors, content payloads, permission requests or GUI mutations are accepted. Admission returns request metadata only, not evidence of execution.
- A future trusted transport adapter must authenticate both live endpoints independently of wire data, including same non-root UID, GUI-session identity, independently pinned process identity, and exact connection instance. The model compares the adapter's supplied facts; it does not obtain or verify macOS audit tokens, process signatures, boot/start identity or actual GUI-session membership. Digests are not credentials. Local diagnostic approval must be supplied by a trusted local authority, not a remote request.
- The reference-owned, mutex-protected admission state cannot be forked by value copying. Session lifetime is at most 60 seconds and each request has at most 5 seconds of remaining budget. The future adapter must supply a fresh monotonic clock observation and serialize identity acquisition with admission; clock regression closes the instance.
- Accepted IDs are retained without eviction (64-request cap); exact successor sequence required. Revocation, disconnect, mismatched peer and expiry close the session. No reconnect/resume or authorization restoration from old receipts. The model does not imply that an already admitted operation can be recalled, and no dispatch or publication API exists.
- Prior A05 capture guards and existing C/Swift routes remain unchanged.

## Actual tests

- Initial 208 XCTest passed (10 A06 cases).
- Reviewed reference ownership to prevent accidental state forks; added alias/revocation and malformed/identical identity regression tests.
- Final SwiftPM XCTest: 210 passed, zero failures, including 12 A06 tests covering strict envelope, malformed/oversized/duplicate data, protocol, scope, root/UID/session, endpoint changes, deadline, replay/sequence, capacity, disconnect, revocation, clock regression and reference aliasing.
- The new model and existing StrictJSON source passed Swift 6 language-mode type checking for arm64 and x86_64 targeting macOS 13. This is not Intel execution or a new universal Release binary.
- Local evidence directory: ~/Developer/XYZLCU-A06-QA.hUTM8e (swift-test.log, final-swift-test.log, typecheck-arm64.log, typecheck-x86_64.log).

## Open gates / next step

A06 remains partially complete. Design the real, authenticated local transport adapter and response/publication protocol; verify live endpoint signing/audit identity and GUI-session membership, framing, bounded transport reads/writes, lifecycle, reconnect, concurrency, timeout, revocation and actual peer rejection. Do not wire admission directly to GUI execution. Any later GUI capability requires separately verified authorization, scope, dispatch and result checks. A07 routing and all actual TCC/Agent gates remain open. Do not treat injected identity tests as authenticated IPC evidence.
