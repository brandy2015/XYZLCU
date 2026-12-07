# 0.14.0-dev.10 scheduler priority and dependency DAG

Date: 2026-12-07. Apple silicon MBP. Base 1e63f2045c121698340899a73a72dd7ae3fa3919.

## Plan extension

Existing schedule JSON plans remain valid. Optional task fields: priority (integer 0...9, default 0), depends_on (unique task IDs in the same plan, default empty). Higher priority wins among ready tasks; ties use original plan order. Same-PID FIFO is an implicit dependency, including reads. Explicit forward references across PIDs are allowed if the combined graph is acyclic. Priority cannot bypass either dependency type.

Example shape (requires already bound named sessions and real field IDs):

    {"slots":2,"timeout_ms":5000,"tasks":[{"id":"first","session":"agent-a","argv":["set-text","--id","field-id","--","test"]},{"id":"read","session":"agent-b","argv":["value","--id","field-id"],"priority":9,"depends_on":["first"]}]}

## Implementation
- Reject malformed priorities, missing/duplicate/self dependencies and explicit cycles during parse. Validate combined graph after all focus bindings are resolved, before any task launches. No new command grammar, dependency, permission or deployment target.
- Bounded in-memory queue with existing 32-task / 1...4-slot limits. Ready tasks require all prerequisites completed. Failure propagates through explicit and implicit edges to a fixed point; return blockedBy IDs and distinguish explicit dependency failure from same-PID predecessor failure.
- A scheduled set-text must return verified=true as well as complete successful output/exit. This is target readback confirmation, not proof of every business side effect. Independent ready tasks may progress.
- Preserve original timeout, process identity, session/application gates and inherited scheduler flock. Pending or active deadline outcomes return exit 75; no replay or forced child termination.
- No priority preemption, cross-batch priority, persistent queue, dynamic resource allocation, durable journal, or general cancellation. Deadline expiry is not evidence that an already running operation did not occur.

## Actual acceptance

| Suite | Pass | Skip | Fail |
| --- | ---: | ---: | ---: |
| IdentityProofTests | 146 | 0 | 0 |
| Transport/command/batch | 25 | 0 | 0 |
| Isolation routing | 25 | 0 | 0 |
| Scheduler native fixture | 17 | 0 | 0 |
| Named-session regression | 32 | 1 | 0 |
| Isolated native read fixture | 14 | 1 | 0 |

CLI/MCP focus policy passed separately. The two skipped pointer comparisons reflect external pointer activity, not successful checks. Native fixture verified actual dispatch ordering for a one-slot priority queue, preservation of same-PID FIFO, cross-PID forward dependency completion, explicit/combined cycle refusal before any write, transitive dependency failure across PIDs and independent work completion. Existing native stall test returned after 825.27 ms with an 800 ms budget; original child retained its scheduler lease and another PID completed. Sample timing, not a real-time guarantee.

Reproduce:
    swift test --filter IdentityProofTests
    python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --scheduler
    python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --agent-sessions
    python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --isolated-wait-text
    python3 -B scripts/transport_deadline_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu
    python3 -B scripts/read_isolation_transport_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu
    python3 -B scripts/focus_policy_test.py .build/debug/xyzlcu-core

## Remaining

Dynamic resource scheduling, persistent task queue, monitoring and recovery, more command routes, output-limit/stale-binding race and long-duration stress acceptance, traditional application menu dispatch, universal Release rebuild, Intel runtime and formal distribution remain outstanding. No stable installation changed.
