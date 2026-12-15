# A06 — bounded local diagnostic transport — 2026-12-15

M4 isolated QA, base 93faf8999b7bde3e50437303c986af664f113d84. Development-only additions. No production listener, daemon registration, installed upgrade, permission change or GUI dispatch.

## Implementation

- AgentIPCFrameTransport.swift: four-byte big-endian frame length, nonempty payload up to 4096 bytes, bounded exact reads and writes, one absolute monotonic transport budget (1–5000 ms), nonblocking connected stream descriptors and SO_NOSIGPIPE preparation. Refuse invalid length, truncation, timeout and transport errors.
- The owner must exclusively own the descriptor, prepare it before use, serialize exchanges and close after any failure. The helper does not own descriptors, authenticate peers, establish a listener or manage reconnects. The transport timeout does not imply cancellation of an admitted operation.
- AgentIPCAdmissionReceipt binds protocol, session, request UUID, sequence, operation and SHA-256 of the exact original request bytes. Its only disposition is admitted_not_executed. It is not a signature, MAC, authentication proof, execution receipt, TCC grant or once-only publication permit. An authenticated transport and pending-response lifecycle are still required.
- Existing diagnostic admission scope remains unchanged: no arbitrary command, target, path, content or permission operation.

## Actual verification

SwiftPM XCTest: 220 passed, zero failures, including 10 new transport/receipt cases. Actual AF_UNIX socketpair byte exchange in the test process exercises request admission and response matching with injected endpoint facts, multiple frames, split writes, maximum payload, invalid sizes, truncated header/body, partial body timeout and a shared nonrenewing budget. Receipt tests reject a different request, semantically equivalent but byte-different JSON, false execution disposition and unknown fields. Split writes may be coalesced by the OS; this is not a guaranteed partial-recv scheduling test.

The new module plus AgentIPCAdmission and StrictJSON passed Swift 6 language-mode type checking targeting macOS 13 for arm64 and x86_64. No Intel runtime or new universal Release build is claimed.

Local logs: ~/Developer/XYZLCU-A06-TransportQA.vynl83/swift-test.log, typecheck-arm64.log, typecheck-x86_64.log.

## Open gates

A06 is not complete. The socketpair is real kernel IPC transport exercised within one test process, not an authenticated cross-process Agent connection. Next implement and verify independently authenticated live endpoints, actual GUI-session/UID and signing identity, locally approved connection establishment, once-only response publication, connection owner lifecycle and real disconnection/concurrency/backpressure tests. No unauthenticated listener, GUI routing or authorization fallback. A07 and other real Agent acceptance gates remain open.
