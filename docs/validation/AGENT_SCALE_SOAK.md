# 50-client bounded stress acceptance

Baseline: 0.13.0-dev.5, commit c5ffeb574d70f95606fa5b8a4a503539b903fd28.
Tested on the authorized Apple silicon MBP (36 GiB physical RAM).
This follow-up changes the test runner and documentation only, not the
installed production CLI/core.

## Reproduce

    XYZLCU_QA_CLIENTS=50 XYZLCU_QA_WORKERS=50 XYZLCU_QA_CLAIM_ROUNDS=4 XYZLCU_QA_WRITE_ROUNDS=100 XYZLCU_QA_MIN_SECONDS=30 PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --agent-stress

Build the core from the baseline or a compatible candidate first.
The existing default stress settings remain 20 clients, eight concurrent
slots, three claim rounds and at least ten write rounds. Test-only
environment settings are bounded: clients 4–50, slots 2–clients,
claim rounds 1–10, minimum write rounds 1–200, minimum write duration
0–120 seconds. The write loop is capped at 400 rounds; failing to reach
the configured minimum is a failure, not an indefinite run.

Use repository-owned disposable fixtures only. Same-PID writes still
serialize. Only explicitly typed pre-dispatch busy denials may be retried,
with bounded attempts and an independent check of the exact session and
window before retry. Never retry uncertain dispatched actions.

## Observed result

The 50-client test used 50 concurrent execution slots during claims,
two native fixture processes, and four document windows during writes.
It does not represent 50 distinct running applications.

- 39 integration checks passed, zero failed, zero skipped.
- 200 claims across four rounds: exactly eight owners admitted and 192
  competing claims refused. One owner per target window per round.
- 400 direct AX writes across 100 rounds, all independently read back.
- 423 typed busy denials across claim and write contention handling.
- Write phase 39.58 s; complete stress phase 45.20 s; complete integration
  invocation 61.31 s (including the existing fault-injection checks).
- All 50 stress namespaces removed. Owned window reservation records
  absent and both application flocks acquirable after cleanup.
- Neither fixture became frontmost. Existing real user bindings were not
  retargeted. No global input was sent by the stress actions.

### CLI end-to-end timing

Includes process startup, contention refusals, and any readback performed
by the individual command; these are not pure AX API timings.

| Command | Samples | p50 (ms) | p95 (ms) | Max (ms) |
|---|---:|---:|---:|---:|
| focus start | 204 | 684.31 | 731.64 | 766.14 |
| focus status | 463 | 34.38 | 57.52 | 122.47 |
| focus stop | 62 | 11.19 | 14.32 | 15.14 |
| set-text | 665 | 93.39 | 190.09 | 252.63 |

### Resource observations

RSS samples in KiB from the two owned AppKit recipient processes:

| Fixture | Baseline | Sampled peak | Final |
|---|---:|---:|---:|
| First | 83888 | 84112 | 84112 |
| Second | 83168 | 83552 | 83552 |

These are intermittent recipient RSS observations, not controller heap
measurements or proof of absence of leaks. No 24-hour soak or 50 distinct
application test was performed. No production hard deadline or new
worker cancellation feature was added. The earlier 104 Swift unit tests
and 30/12/20 integration results remain the verified dev.5 baseline;
this test-only change did not rerun the unit suite or rebuild the binary.

Raw local test report: build/agent-stress-integration-results.json.
