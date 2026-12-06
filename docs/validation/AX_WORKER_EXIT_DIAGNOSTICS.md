# AX worker exit diagnostics — 0.13.0-dev.5

The existing scoped worker receipt records the worker's PID and process
birth identity before invocation. Old receipts without that field remain
readable, but cannot prove the worker identity. worker-status / MCP
worker_status additionally report:

- workerIdentityAtProbe: notRecorded, identityMatches, identityChanged,
  notPresentAtProbe, or unverifiable. A matching identity is not proof
  of responsiveness or even non-zombie process state.
- sessionGateAtProbe and applicationGateAtProbe: exclusiveHolderAtProbe,
  noExclusiveHolderAtProbe, notPresent, or unverifiable. Each observation
  is separate; neither identifies the holder nor grants a transaction.
- recordAgeSeconds: wall-clock age since the last persisted update.
  Clock changes can affect this field; do not treat it as a deadline.
- receiptChangedDuringProbe: detects changes across the diagnostic
  snapshot. Even an unchanged receipt is not proof of provider state.

The lock probe opens only an existing owner-private regular inode,
without following the final symlink, and briefly attempts a nonblocking
shared flock. The descriptor is closed immediately. It can briefly
contend with an exclusive writer; never poll aggressively. The probes
are not an atomic cross-gate snapshot and cannot be used to authorize
mutation, forced unlock, or replay.

## Real interruption acceptance

The isolated AppKit fixture exposes a separate four-second action
and independently publishes its started/completed state and count.
The test creates a unique namespace, starts a scoped async worker,
checks the receipt's task, session, target PID/window, worker PID/birth,
exact test executable and worker argv, and terminates only that
disposable CLI worker. It never signals the target app or real user
processes. This fault injection exists only in the integration runner,
not the production CLI/MCP. It requires an owned local fixture.

Observed: the worker exited, both kernel gates became available,
the receipt remained invoking and required acknowledgment, and the
recipient independently completed the original action exactly once.
An attempted repeat received AX_WORKER_OUTCOME_UNRESOLVED without
dispatch. Explicit acknowledgment preserved the unknown phase;
a distinct counter action subsequently returned AX success with
independent readback. This is evidence of an ambiguous result after
actual worker death, not evidence of a provider cancellation facility.

104 unit tests, CLI/MCP focus policy and 30/30 agent-session
integration checks passed in the initial debug run, without skipped
checks. The existing slow-action test again observed AX error -25204
after recipient completion. No fixture activation or global keyboard/
mouse input was used.

## Remaining boundaries

There is no production worker termination or hard timeout command.
A provider can continue work after a client exits or a messaging error;
the cooperative app gate cannot guarantee provider-side quiescence.
An unresolved receipt blocks new async dispatch in its own namespace,
not every synchronous command or external automation client. Acknowledgment
requires separate observation and both gates; it is not business success,
cancellation or authorization to repeat. Status probes cannot distinguish
all hung-provider or process states. No continuous monitoring is implied.

Reproduce on the authorized host using disposable fixtures only:

    swift test --filter IdentityProofTests
    python3 scripts/focus_policy_test.py .build/debug/xyzlcu-core
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --agent-sessions
