# Exclusive cooperative window ownership — 0.13.0-dev.2

## Contract

The current-version focus session reserves an exact document identity:
PID, window ID, process birth, binding path and session UUID. The existing
per-application flock serializes reservation updates and the per-session
flock protects its binding. Separate application processes can operate
concurrently; same-process writes still serialize.

The private reservation is published atomically before the authoritative
lock.json binding update. Only a matching active binding establishes its
owner. On focus start/switch and before an actual focused write, the target
identity and ownership are checked. A different active owner receives
WINDOW_ALREADY_RESERVED without dispatching input. Failed switches leave
the original session unchanged. Rechecking the captured binding under
both gates prevents a stale command from claiming on behalf of a replaced
session. Previously created canonical default and named sessions are
discovered during migration; current-version custom socket roots also
publish reservations.

Reservation records are bounded, owner-only regular files; the reader
does not follow the final file symlink. Missing or changed authoritative
binding, or a different process birth, can make a record stale. A corrupt
or unprovable record fails closed (WINDOW_RESERVATION_UNAVAILABLE);
it is not silently overwritten. Scanning known namespaces is bounded.
A process crash between reservation publication and binding write leaves
a recoverable unmatched record. No age-based stealing of a live binding.

On stop or successful switch the original binding is released/replaced
first, then only its exact reservation is removed under the relevant
app gate. If cleanup cannot acquire that gate or inspect the record,
the output includes reservationCleanup or previousReservationCleanup;
the unmatched stale record may be recovered by a future claimant.
A deferred cleanup result is not an upload or other action success.
The app flock files are retained; never unlink an active flock file.

## Actual verification on Apple silicon MBP

- 101/101 Swift unit tests and CLI/MCP focus-policy regression passed.
- 22/22 multi-agent AppKit integration checks passed, including named
  and custom-root default duplicate claims, preserved failed switch,
  explicit transfer after stop, same-PID busy refusal, distinct-PID
  concurrent writes, async worker lock retention, exact owner cleanup,
  corrupt-record refusal, and a concurrent claim race over a simulated
  stale record. The two owned fixtures did not become frontmost.
- The pre-existing real Safari default binding to window 426 was
  checked using a new temporary named session and candidate core:
  WINDOW_ALREADY_RESERVED, zero global events, rejected session not
  active, and the original default session/window unchanged. No real
  user content was modified in that check.
- The Safari page was no longer the XYZRemote subscription upload page.
  No further upload attempted. This feature does not fix a disabled
  provider confirmation button.

## Limitations

This is a cooperative same-user ownership protocol, not a macOS
security sandbox or protection from humans, uncooperative tools,
older versions or unscoped legacy commands. Before using concurrent
agents, upgrade all participants and assign separate session names.
A pre-upgrade binding under an arbitrary custom socket directory
cannot be discovered automatically; stop such clients or migrate them
before concurrent operation. A reused window ID within the same
process lifetime may be indistinguishable from the original document;
retain the existing conservative identity and stop/switch explicitly
when the target changes. No forced focus, global input, permission
changes, app activation, or provider-specific disabled-control bypass.

## Reproduce

    swift test --filter IdentityProofTests
    python3 scripts/focus_policy_test.py .build/debug/xyzlcu-core
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --agent-sessions
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --file-panel
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --focus

Use only the repository-owned disposable fixtures for concurrent
mutation and record-corruption tests. Never edit a user's real binding
or reservation records to run a test.

Final dev.2 debug regression: 101/101 unit tests, 22/22 agent-session checks, 12/12 file-panel checks and 20/20 original focus checks passed; no skipped checks. CLI/MCP focus policy passed. The live Safari duplicate-claim verification was performed immediately before the final bounded-record reader and cleanup refinements.
