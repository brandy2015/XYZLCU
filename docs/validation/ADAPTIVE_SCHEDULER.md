# 0.14.0-dev.11 adaptive scheduler admission

Date: 2026-12-07. Apple silicon MBP, 36 GiB RAM, 14 logical CPUs. Base 2984f68e0c8404f27d28b3cd26631f284727eae6.

## Implementation

- Optional top-level JSON resource_policy is fixed (default, original behavior) or adaptive. Existing plans remain valid. Slot ceiling remains 1...4, maximum batch size 32, unchanged command grammar.
- Adaptive starts at one admission slot. Host CPU busy ratio is computed from successive Mach CPU tick samples, no more often than once per 250 ms. First sample has no delta. At >=85% CPU busy, cap admission at one; invalid or unknown samples conservatively cap at one (or retain zero after a pause). Between 60% and 85%, hold capacity, with a one-slot recovery from zero. At <=60%, three consecutive samples increase the limit by one, up to the plan ceiling.
- Public DispatchSource memory-pressure notifications override CPU policy: warning admits at most one, critical admits none. Recovery restarts CPU sampling. Notifications are advisory, asynchronous, and do not provide an initial verified pressure snapshot. No observed notification is reported as none; this is not proof of available memory.
- Lowering admission does not terminate, preempt or release leases for active workers. Per-PID FIFO and explicit DAG still gate all launches. Existing deadlines and failure propagation remain authoritative.
- Resource result includes mode, minSlots, maxSlots, finalSlots, samples, adjustments, lastCPUBusy when available, lastPressureNotification, perPIDLimit=1 and approximate backpressureMs (elapsed while ready work was deferred by a reduced admission limit). Fixed mode reports fixed slot limits. These are batch observations, not a hard process CPU/memory quota, global scheduler or SLA.
- No dependencies, deployment target, permissions or production installation changes.

Example:
    {"resource_policy":"adaptive","slots":2,"timeout_ms":5000,"tasks":[{"id":"read","session":"agent-a","argv":["value","--id","field-id"]}]}

Requires an existing valid named focus binding.

## Actual validation

Final Debug on MBP:
| Suite | Pass | Skip | Fail |
| --- | ---: | ---: | ---: |
| IdentityProofTests | 149 | 0 | 0 |
| Transport/command/batch | 25 | 0 | 0 |
| Isolation routing | 25 | 0 | 0 |
| Scheduler native fixture | 18 | 0 | 0 |
| Named-session regression | 33 | 0 | 0 |
| Isolated native read fixture | 15 | 0 | 0 |

CLI/MCP focus policy passed separately. Total counted checks: 265. Resource controller tests cover growth, ceiling, CPU reduction, memory warning and critical transitions, invalid samples and interrupted recovery. Plan parser tests cover default, fixed, adaptive and invalid values.

The owned native adaptive fixture paused one provider temporarily while scheduling another PID, and verified exact writes, per-PID order and unchanged foreground. First run: 1 to 2 slots, six CPU samples, 1247 ms recorded backpressure, peak two workers. Final run: 1 to 2 slots, six CPU samples, 745 ms recorded backpressure, last CPU busy fraction 0.23295454545454544, one adjustment, peak two workers; no memory-pressure notification observed. Existing stall test returned in 829.83 ms for 800 ms budget and retained lease until actual child exit. Individual samples, not general performance bounds.

System warning/critical memory-pressure notification delivery and timing were not induced or verified in this run; transition logic only has deterministic unit tests. No artificial memory exhaustion or production load injection was performed.

Reproduce:
    swift test --filter IdentityProofTests
    python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --scheduler
    python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --agent-sessions
    python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --isolated-wait-text
    python3 -B scripts/transport_deadline_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu
    python3 -B scripts/read_isolation_transport_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu
    python3 -B scripts/focus_policy_test.py .build/debug/xyzlcu-core

## Outstanding

Live pressure delivery under controlled safe conditions, long-duration resource stress, persistent task journal/monitor/recovery, stateful read isolation, broader command routes, traditional native menu acceptance, universal Release rebuild, Intel runtime and distribution remain outstanding. Stable 0.13.0 unchanged. No production daemon restart.
