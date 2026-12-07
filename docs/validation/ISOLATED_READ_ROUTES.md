# 0.14.0-dev.8.5 isolated focused read routes

Date: 2026-12-07. Apple silicon MBP. Base 71789da709bf4440ea440bf931a6b2cdeee4644c.

## Implementation
- Extend ReadIsolationPolicy to find, value and selector wait, preserving wait-text and the single owned disposable reader. Existing 100...10000 ms opt-in budget and combined 1 MiB output cap remain. No new write path or process termination target.
- Reject cached refs, menu queries, numeric wait, bypass/identity flags, embedded NUL, duplicate/conflicting selector options, and nonmatching command grammar. Explicit selection is required for find and wait. Limit request environment passed to child to the command timeout setting; parent binding and wire deadline remain inherited.
- On isolated search ownership uncertainty, reject instead of silently skipping a node. Isolated value uses a multi-attribute read and rejects transport-incomplete metadata; optional unavailable attributes may be omitted. Isolated wait refuses a vanished target instead of returning gone. Ordinary non-isolated routes retain prior behavior.
- C/Swift CLI and MCP do not silently fall back to direct execution for explicitly opted-in supported reads on missing/old daemons or direct mode. Worker remains an implementation detail; named-session isolation is not implemented by this daemon route.
- No stateful observation snapshot or compact reference cache is transferred. Daemon remains sequential; reader isolation only bounds the wait for its own disposable process. Does not cancel the provider callback, prove target-side read purity, or cancel mutation. No general hard real-time SLA.

## Actual tests
Final Debug, zero failures:
| Suite | Pass | Skip |
| --- | ---: | ---: |
| IdentityProofTests | 141 | 0 |
| Transport/command/batch | 25 | 0 |
| Isolation routing | 25 | 0 |
| Isolated native read fixture | 14 | 1 |
| Focused read regression | 10 | 0 |
| Bounded deep search | 9 | 0 |

CLI/MCP policy also passed. First expanded native fixture iteration 13/13 before adding value-stall and positive client routing checks. Final fixture skips one pointer comparison due to external activity, not counted as passed. Native fixture verifies all four normal read routes, actual C/Swift CLI and MCP find success, safe refusal of conflicting scopes, no false absence/partial result and target counter/text unchanged.

| Final blocked read | Budget ms | Return ms | Next daemon version ms |
| --- | ---: | ---: | ---: |
| wait-text | 600 | 606.24 | 30.97 |
| find | 600 | 607.02 | 3.71 |
| value | 600 | 606.34 | 4.35 |
| wait | 600 | 604.70 | 4.16 |

The native fixture pauses its accessibility label getter up to two seconds. The value case stalls its target lookup, not an independently stalled AXValue getter. Each case reached the getter, returned deadline error without incomplete result, and queried the daemon before releasing the provider. These are individual measured samples, not percentiles.

Reproduce:
    swift test --filter IdentityProofTests
    python3 -B scripts/read_isolation_transport_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu
    python3 -B scripts/transport_deadline_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu
    python3 -B scripts/focus_policy_test.py .build/debug/xyzlcu-core
    for suite in isolated-wait-text focus-reads bounded-deep-search; do
      python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --$suite
    done

## Remaining
Stateful read isolation, concurrent admission and scheduler, synchronous mutation unknown outcomes, comprehensive soak, native traditional menu dispatch, universal Release rebuild, Intel runtime and formal distribution outstanding. No production daemon restart or stable install. No dependency or deployment-target change.
