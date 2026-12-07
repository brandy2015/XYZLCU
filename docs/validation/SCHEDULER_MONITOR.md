# 0.14.1-dev.1 scheduler monitoring foundation

2026-12-07; MBP Apple silicon, base 3ab3ab94230d6eb7568d179d414592f82bea2e1d.

## Contract

Local CLI:
    xyzlcu schedule-status BATCH_ID
    xyzlcu schedule-watch BATCH_ID --timeout-ms 1000

Watch accepts 100...30000 ms, samples at up to four times per second and emits changed NDJSON frames. A terminal journal phase exits 0 with record_terminal; an active record at the cooperative deadline exits 75 with watch_deadline. A terminal record does not guarantee all worker effects are resolved. Observation is separate from recorded state: identityMatches, identityChanged, notPresentAtProbe, unverifiable, notRecorded. PID plus same-UID process birth is a point-in-time diagnostic, never responsiveness, task completion or safe replay. Old journals decode without the optional fields. Birth may be unavailable for very short-lived children. Status reads one record per snapshot. No signal other than process existence query, no AX action, no lease release or automatic recovery. Local output backpressure and synchronous filesystem reads can exceed the cooperative watch deadline. Not a resident service or hard realtime event feed; intermediate states can be missed.

## Actual Debug validation

- 153/153 Swift unit tests.
- 24/24 scheduler native fixture checks, zero skips. New tests cover terminal watch, active watch deadline with supervisor/worker identity, and real disposable supervisor crash with live worker. Existing lease and recovery checks passed.
- 25 transport and 25 isolation routing checks passed.
- 110 core selftest checks and 68 structured identity/consumer assertions passed; CLI/MCP focus policy passed.
- No dependency or deployment-target changes. No Release rebuild or production installation. Stable 0.14.0 unchanged.

Remaining: resident admission service, history lifecycle, predispatch cancellation, live memory-pressure tests, broader interaction compatibility and Release acceptance.
