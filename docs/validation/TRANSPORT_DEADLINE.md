# Transport deadline and no replay — 0.14.0-dev.8 first stage

## Implementation

- C client and Swift forwarding: bounded nonblocking connected Unix socket
  reads/writes under a single monotonic exchange budget. Default 120,000 ms;
  optional XYZLCU_SOCKET_TIMEOUT_MS, integer 100...120000. Invalid values use
  the default. The request cap is 16 MiB and reply cap is 128 MiB. The wire
  carries a same-host CLOCK_MONOTONIC deadline in milliseconds. The server
  rejects expired or malformed deadlines before command execution; omission
  remains compatible with existing clients. The receive phase must reach EOF
  within 5 seconds and the reply write is bounded to 10 seconds.
- Timeout, malformed response, truncated binary frame or trailing bytes after
  dispatch returns exit 75 TRANSPORT_OUTCOME_UNCERTAIN. No local fallback.
  Explicit version mismatch remains eligible for the existing fallback.
  An explicit daemon stop request also has a bounded exchange and does not
  send a signal solely because that exchange timed out.
- CLI/MCP batch checks use a monotonic between-step budget (default 120s,
  XYZLCU_BATCH_TIMEOUT_MS accepts 100...120000). Expiration refuses the next
  step, and codes 5/75 stop the sequence despite continue-on-error.
  Earlier successful steps may have executed.
- No new dependency, permissions change or stable binary replacement.

## Limits

This is not a whole-command hard deadline. Socket connect, pre-send stdin
collection and serialization, daemon queueing, synchronous AX IPC, provider
callbacks, in-flight steps and process cancellation are not comprehensively
bounded by this patch. The server checks expiry before execution, not before
every internal mutation. A client timeout never proves that an action did not
execute. Socket byte caps are not process-memory guarantees. No changes to
the shared daemon's sequential execution architecture or named-session
scheduler. dev.7 regression failures still require acceptance.

## Actual acceptance — 2026-12-07

Apple Silicon MBP, Debug. First C build failed due to string escaping;
corrected and rebuilt. Final IdentityProofTests: 134 passed, zero failed.
Private socket fixture: 15 checks passed (six per client, isolated daemon
expired request plus succeeding valid request counted as one paired check,
CLI batch expiry, MCP batch expiry). Both clients preserve valid binary
reply handling, reject malformed mismatch/trailing/invalid responses, stop
after a delayed reply without fallback, and accept explicit version mismatch.
The isolated daemon rejects an expired request before execution. The
CLI/MCP batch test refuses a second step after a 250ms sleep exceeds the
configured 100ms between-step budget. No GUI action is sent by these tests.

Reproduce:
    swift test --filter IdentityProofTests
    python3 scripts/transport_deadline_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu

No Release/universal build, installation or end-to-end GUI cancellation
acceptance performed. Stable 0.13.0 remains unchanged.
