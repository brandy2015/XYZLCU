# XYZLCU 0.14.1 release acceptance

2026-12-07; Apple silicon MBP, macOS 27.2.1, Xcode 27.2. Minimum macOS 13 unchanged. Base f271e2f.

## New service contract

Explicit local command `xyzlcu schedule-service` serves ~/.xyzlcu/scheduler.sock with mode 0600 under a private directory, an exclusive service lease and peer UID verification. One EOF-terminated JSON request per connection, one bounded input reader, listen backlog 8, one active batch, eight waiting batches, 128 accepted IDs per service lifetime. Input limit 256 KiB plus envelope allowance and one-second read/write budgets. Operations submit/status/stop; submission requires unique batch_id and existing focus bindings. Revalidate pinned UUID/PID/window/process birth before execution. Status is metadata, not raw task output. Acceptance is in-memory only, and journal deduplication occurs at dispatch. No network listener, auto-retry, launchd registration or persistent queue.

Example:
    {"batch_id":"local-test","slots":1,"timeout_ms":5000,"interaction_interval_ms":250,"tasks":[{"id":"read","session":"agent-a","argv":["value","--id","field-id"]}]}

The bundled scheduler_client.py accepts submit PLAN.json, status and stop. The service processes clients serially at admission while execution continues on the main thread. Stop or process stop signals discard waiting batches; the already-dequeued batch can finish. A nonzero batch result halts further dispatch and exits the service; inspect available journal records, never assume an absent record proves no prior action. Service stop is not force cancellation; current journaled batch supports schedule-cancel for eligible tasks. Status is unavailable after service exit. No new permission or background launch.

The optional interaction_interval_ms is 0...5000 ms, default 0, batch-local, per PID, measured after verified set-text completion. It does not apply to general click/press or across batches; no jitter, HID injection, platform restriction bypass or automatic retries. Existing command deadlines, verified writes and ownership protections apply.

## Validation

Final universal build: both architectures for both binaries; strict ad-hoc signature checks passed, version strings 0.14.1, no compiler warning in build log. Swift Debug 157/157; core Release selftest 110 and 68 structured assertions, transport 25 and isolation routing 25, MCP config/framing and focus policy passed. Actual installed 0.14.0 binary pair copied into isolated prefix, upgraded to 0.14.1, rolled back and upgraded again; matched versions. Installer fixture tests cover interruption, concurrent install, signatures, pair mismatch, stable MCP path and downgrade guard. Initial installer run failed missing json import; corrected and final installer rerun passed. Initial Debug scheduler service fixture returned empty JSON response when slow-client test ran alongside paused provider; splitting slow-client check from short-lived paused fixture yielded 33/33 on Debug and final Release. Earlier failures retained, not counted as passes.

| GUI suite | Pass | Skip | Fail |
| --- | ---: | ---: | ---: |
| agent-sessions | 33 | 0 | 0 |
| agent-stress | 42 | 0 | 0 |
| bounded-async-path | 5 | 0 | 0 |
| bounded-deep-search | 9 | 0 | 0 |
| bounded-legacy-ax | 8 | 0 | 0 |
| bounded-legacy-menu | 9 | 0 | 0 |
| bounded-observe | 9 | 0 | 0 |
| bounded-popup-search | 6 | 0 | 0 |
| bounded-press-search | 8 | 0 | 0 |
| bounded-scroll-search | 8 | 0 | 0 |
| command-deadline | 6 | 0 | 0 |
| diff-retry | 6 | 0 | 0 |
| file-panel | 12 | 0 | 0 |
| focus-reads | 10 | 0 | 0 |
| focus | 20 | 0 | 0 |
| isolated-wait-text | 15 | 0 | 0 |
| lock-capture | 9 | 0 | 0 |
| popup-selection | 7 | 0 | 0 |
| range-controls | 11 | 0 | 0 |
| scheduler | 33 | 0 | 0 |
| table-rows | 15 | 0 | 0 |
| web-controls | 12 | 0 | 0 |

Total 293 checks, zero skips/failures in the final 22 Release suite runs. Native tests verify real deterministic 250 ms spacing after verified write, eight queued batches across independent socket connections, duplicate and overflow refusal, service singleton, bounded partial client, stop discarding queued work while active provider continues, and the packaged Python client's status command. 50-client stress used eight concurrent client slots, three claim rounds and ten write rounds; 42 checks passed, all 50 namespaces cleaned. Not long-duration soak or real-time guarantee.

## Upgrade and remaining constraints

New default-prefix installer refuses numeric stable versions older than 0.14.1 when incompatible cancelled or archived metadata is present. It does not alter/delete records; no general migration or protection from old standalone installers/direct old writers. Do not mix versions. Optional birth metadata is backward-readable, but cancelled state and archive IDs are not old-writer compatible. Atomic publication is not power-loss durability. No new dependencies, permissions or deployment target changes.

No Intel hardware runtime, notarization, real critical pressure delivery, durable queued payload, auto-resume, wider click/gesture reliability, verified system-service registration or long-duration stress included. Production service is not automatically started by the installer.
