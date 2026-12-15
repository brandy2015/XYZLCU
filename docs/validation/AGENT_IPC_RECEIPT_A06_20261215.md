# A06 — once-only diagnostic receipt consumption and child-process fixture — 2026-12-15

M4 isolated QA worktree, base 982f1c62969fd254056c312102e19acd9fa70ffd. Development-only. No production listener, installed upgrade, GUI operation, new permission or Agent signing change.

## Implementation

- AgentIPCPendingReceipt is a reference-owned, mutex-protected client-side single-flight ledger. It registers exact wire bytes through the existing admission model before send and consumes only the matching receipt. The live connection facts, monotonic clock, session expiry, per-request deadline, and exact original byte digest are checked; a duplicate/unsolicited receipt, mismatched receipt, changed/missing peer, expiry, revocation, or disconnect closes this ledger. The same request cannot be registered again. A failed transport must close the real connection and disconnect the ledger. No external callback runs under its mutex.
- Consumption returns locally retained request metadata only. It is not an execution result or an atomic external publication transaction; it cannot recall metadata already returned. The caller must serialize real identity acquisition, I/O and publication. Production peer authentication and the production sink remain open.
- IPCProcessFixture.swift and ipc-process-checks.py run two disposable independent child processes over an inherited private AF_UNIX socketpair. The fixture uses the actual framing, admission, receipt and consumption code; peer identity is deliberately synthetic and not a macOS credential. No listener or generic command dispatch. Existing Agent build explicitly lists its source files; the fixture is not included in the signed app.

## Actual verification

- SwiftPM XCTest: 228 passed, zero failures, including 8 new ledger cases (successor/replay, one pending, wrong/old/unsolicited receipts, changed peer, time bounds, revocation/disconnection).
- Swift 6 language-mode type checking for arm64 and x86_64 targeting macOS 13: passed for the relevant source and fixture.
- arm64 test executable built and executed. Four separate child-process pairs passed: normal once-only consumption, duplicate refusal, wrong digest refusal, and peer EOF/disconnect. No Intel runtime test, new universal release or real signature authentication is claimed.
- Local SDK headers expose LOCAL_PEERTOKEN and kSecGuestAttributeAudit / SecCodeCopyGuestWithAttributes. Header availability alone does not establish production support, peer provenance or a passing authentication implementation.

## Open gates

A06 remains partial: authenticate both live endpoints with audited code identity and GUI-session binding, establish the locally approved production connection, verify its actual peer lifecycle, concurrency/backpressure, and integrate once-only publication at the actual host sink. Never substitute synthetic fixture identity or inherited socket metadata for production authentication. A07, A04 and actual OS authorization gates remain open.

Local evidence: ~/Developer/XYZLCU-A06-ReceiptQA.ZRLqDl/swift-test.log, typecheck-arm64.log, typecheck-x86_64.log, process-checks.log. The fixture is test-only.
