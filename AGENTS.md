# Using XYZLCU from an agent

Use this workflow when the user asks you to work in a Mac window through XYZLCU. For setup and copyable chat prompts, see the [quickstart](docs/AGENT_QUICKSTART.md) or [中文入门](docs/AGENT_QUICKSTART.zh-CN.md).

1. For a connection test, call `focus_status` with `{}` and report the observed state. The call is read-only. If the tool is missing, direct the user to setup for their local client.
2. Before starting a task, inspect `focus_status` and, if focus is inactive, `lock` with `{"status":true}`. The default binding is shared between clients on the same account. Clarify any conflicting target or failed selection before changing it.
3. List windows for the requested app, for example `windows` with `{"app":"com.apple.TextEdit"}`. Select the actual window `id` from the returned rows. Ask which one when the result is ambiguous. Call `focus` with `action: "start"` and that numeric `window_id`. Keep the returned `session` and `windowId`, and check `available`.
4. Use `observe` on the bound window to identify the control. A compact role such as `TextArea` corresponds to `AXTextArea` in tool arguments. Use `set_text` only for an intended whole-field replacement. Check `verified` and read the same field again before reporting success. For a single TextEdit body, the MCP tool `xyzlcu` accepts `{"args":["value","--role","AXTextArea"]}` for exact readback. If you selected by title, include the same title in the readback. For a button or a scroll, check the resulting state. If a control does not expose the action, report the limitation and keep the user's pointer in place.
5. A missing permission is diagnosed in the same client with `check` and the relevant `permission`, such as `accessibility` for controls. Give the user the host name and setting they need. A text-only task can be completed through accessibility controls.
6. If the user requests a switch, use the new window's actual ID, verify the returned target and reread its controls. A failed switch can leave the previous window selected. When finished, including after an error, recheck the current session. Stop the focus you started with `focus` and `{"action":"stop"}` if it is still yours. Leave any pre-existing or subsequently replaced session with its owner.

## Independent agents (stable since 0.13.0)

For simultaneous agents use distinct XYZLCU_SESSION names and independent MCP configurations. Never share a session name or retarget another agent. Named agents must choose an explicit document window ID. Same-app writes return APP_TRANSACTION_BUSY while another current-version focused operation holds the application gate; inspect before retrying. Named agents do not use global or PID input, clipboard, activation or coordinate mouse fallback. Stop only the binding you created. See docs/validation/INDEPENDENT_AGENT_SESSIONS.md.

In 0.13.0-dev.2, WINDOW_ALREADY_RESERVED means another focus session owns the exact window. Do not stop or switch that session, change its files, or evade its ownership. Use a different explicitly selected window or ask the owner to release it. WINDOW_RESERVATION_UNAVAILABLE means ownership cannot be proven; stop and report the diagnostic. See docs/validation/EXCLUSIVE_WINDOW_OWNERSHIP.md.

Only SESSION_TRANSACTION_BUSY and APP_TRANSACTION_BUSY are typed pre-dispatch contention denials. Reobserve the exact owner and target before any bounded retry; never automatically retry a timeout, ambiguous dispatched action, or reservation conflict. Stress validation: docs/validation/AGENT_TRANSACTION_STRESS.md.

Async AXPress may return taskId; query worker-status or MCP worker_status in the same namespace. A provider error can occur after the action happened. Never blindly retry. Only after independent target inspection may an operator acknowledge the latest uncertainty with worker-ack TASK_UUID --accept-uncertainty; this neither resolves the original action nor releases an active worker. See docs/validation/AX_WORKER_RECEIPTS.md.

Worker status diagnostics in 0.13.0-dev.5 are point-in-time observations, not cancellation or authorization. Do not signal real worker/target processes or force-release locks. Use independent target readback and preserve uncertain results. See docs/validation/AX_WORKER_EXIT_DIAGNOSTICS.md.

The bounded stress runner supports 50 test clients; see docs/validation/AGENT_SCALE_SOAK.md for exact reproduction. Only run it against owned disposable fixtures. RSS and latency samples are diagnostics, not proof of leak-free operation or a production SLA.

Native table_rows requires an exact known AXIdentifier, bounded page inspection and an explicit zero-based index with exact first-cell text for visible selection. Scroll then reobserve; never select an ambiguous duplicate record or replay an unverified dispatch. See docs/validation/SCOPED_TABLE_ROWS.md.

web_choice requires an already-open exact labelled group and a unique separate old/new state-button title. Observe the target, never replay an uncertain action, and verify the business effect separately. See docs/validation/SCOPED_WEB_CHOICE.md.

range_control supports exact native slider IDs and finite paired expected/new values. Read back the value; do not treat it as arbitrary drag-and-drop or retry uncertain operations. See docs/validation/SCOPED_RANGE_CONTROLS.md.

M62 local 0.13.0 follow-up supports a proven ColumnView ancestor chain and explicit file-panel --open-path PATH / MCP open_path. Never force disabled confirmation or replay a possibly dispatched action; sheet closure alone is not receiving-app acceptance. See docs/validation/M62_FILE_PANEL_FOLLOWUP_20261207.md.

0.13.0 includes optional scoped async AX message timeouts, bounded decoded screenshot baselines and synchronized live-frame state. Timeout is not cancellation; preserve uncertain receipts. The 96 MiB limit applies only to retained baseline pixel buffers. Do not claim full-process memory limits or race freedom.

The 0.14.0 development MCP stdio input limit is 1,048,576 bytes per LF-delimited request. Split oversized work into distinct complete requests with independent verification; never replay an uncertain operation. See docs/validation/BOUNDED_MCP_FRAMING.md.

The 0.14.0 development observe/compact paths use bounded child prefixes. resourcePartial=true means do not conclude absence, uniqueness, or unchanged application state. Do not use a truncated projection to authorize a mutation. See docs/validation/BOUNDED_AX_OBSERVATION.md.

## Documentation maintenance

For each implemented capability or release milestone, update both README.md and README.zh-CN.md status/capability tables, link the actual validation evidence, and distinguish stable release, development branch, planned work, failed/skipped checks, and unverified environments. Keep installation instructions tied to the published release. Never imply a development feature is already shipped.

0.14.0-dev.3 async path discovery refuses over-width or unavailable child arrays before creating a worker; it is not a guarantee that every mutation search is bounded. Never weaken scope or force input on a budget refusal. See docs/validation/BOUNDED_ASYNC_AX_PATH.md.

0.14.0-dev.4 focused press uses bounded complete child slices and ordered-prefix selection. Budget/required-read failure refuses before dispatch. An ordinal match is not proof of uniqueness; other mutation searches remain separate. See docs/validation/BOUNDED_SCOPED_PRESS_SEARCH.md.


0.14.0-dev.5 extends bounded complete child reads to focused native popup selection. A budget refusal during menu discovery may follow an already-dispatched open; inspect the popup and its worker receipt before further actions. Do not bypass activity protection. Native selection acceptance remains outstanding; see docs/validation/BOUNDED_SCOPED_POPUP_SEARCH.md.


0.14.0-dev.6 bounds focused scroll and scroll-to target and area discovery. Both requested scrollbar axes must be planned before dispatch; a missing settable axis refuses the plan. Per-axis identity and value readback are checked. A later refusal may follow an earlier successful scroll or axis write; do not retry uncertain work or claim rollback. Scroll-to uses provider-reported visibility, not screenshot evidence; named sessions still do not use keyboard focus fallback. See docs/validation/BOUNDED_SCOPED_SCROLL_SEARCH.md.


0.14.0-dev.7 bounds traditional find/selected-window mutation discovery and full dump. A full dump with resourcePartial=true is not exhaustive. find --all resultLimitMayTruncate=true is not a uniqueness proof. Required metadata transport errors or child budget refusals do not establish absence, including wait --gone. Traditional menu path ambiguity is refused; a dispatched menu error cannot authorize a PID fallback. Native traditional menu acceptance remains outstanding. See docs/validation/BOUNDED_LEGACY_AX.md.


0.14.0-dev.8 first stage: connected transport timeouts and corrupt responses are uncertain outcomes (exit 75), not target-side cancellation. Do not replay automatically. The wire deadline is checked before daemon execution; a previously dispatched operation may still finish. CLI/MCP batch checks stop the next step, not the current operation. Do not describe this as a whole-command hard deadline. See docs/validation/TRANSPORT_DEADLINE.md.


0.14.0-dev.8.1 uses a main-thread cooperative command deadline inherited from wire/worker scope. Exit 75 COMMAND_DEADLINE_EXPIRED refuses additional covered dispatches, not rollback or proof of zero earlier effects. Preserve paired input releases; never kill an in-flight AX worker merely to satisfy a caller deadline. An invoking or prepared receipt can remain unresolved if the worker exits before reporting a terminal phase; inspect the receipt and target instead of replaying. Deadline checks do not cover all legacy routes or interrupt synchronous IPC. See docs/validation/COMMAND_DEADLINE.md.

0.14.0-dev.8.2 routes direct core AX actions and writes through deadline wrappers. Explicit operation-matching unsupported or not implemented can permit optional fallback; uncertain replies cannot. Do not replay posted PID input via clipboard. A paired release may bypass only the deadline check, never the scope/policy guard. Do not claim that release succeeds if policy or the target changed. Universal build is ad-hoc signed, not a public release. See docs/validation/REMAINING_AX_DISPATCH.md.

0.14.0-dev.8.3: an incomplete deep search is not evidence of absence. Treat budget refusal, metadata transport failure and unknown ownership as errors; do not substitute PID or global input. Fingerprints are bounded observation samples, not proof of business effects or absence. Cooperative deadlines cannot interrupt synchronous AX IPC. See docs/validation/BOUNDED_DEEP_OBSERVATION.md.

0.14.0-dev.8.4: optional XYZLCU_READ_ISOLATION_MS applies only to standalone focused wait-text through the current daemon. Read timeout discards output and may signal only its own unreaped disposable read child; never use this mechanism on a target app or write worker. No absence claim after timeout; no local/old-version fallback on explicit isolation. Other IPC and all mutation cancellation are outside this implementation. See docs/validation/ISOLATED_WAIT_TEXT.md.

0.14.0-dev.8.5 expands the opt-in isolated read grammar to wait-text, find, value and selector wait. Only standalone focused requests via the current daemon are isolated. No numeric wait, menu query, cached reference, scope bypass, mutation or embedded NUL. Unknown ownership or incomplete isolated value metadata must fail closed. Do not isolate stateful observation/compact references without an explicit lifecycle design. Existing reader cancellation rules remain unchanged. See docs/validation/ISOLATED_READ_ROUTES.md.

0.14.0-dev.9: schedule is a standalone same-account batch supervisor, not the shared daemon. Only SchedulerPlan.permits commands on existing pinned named bindings. Preserve app/session transaction gates and per-PID FIFO. Never kill a scheduled child or unlock its inherited scheduler flock on deadline; report running outcome uncertain and refuse subsequent batches until all children exit. Do not automatically replay. No persistent scheduler or task-recovery guarantee. See docs/validation/SCHEDULER_FOUNDATION.md.

0.14.0-dev.10: scheduler priority applies only to ready DAG tasks, never to bypass same-PID FIFO. Validate combined explicit/implicit graph before dispatch, propagate failures transitively, and require verified set-text before successful dependency release. Keep inherited admission lease and no automatic replay; dependency success is not proof of every external effect. See docs/validation/SCHEDULER_DAG.md.

0.14.0-dev.11: adaptive resource policy is opt-in and advisory; never interpret absence of a memory-pressure notification as proof of sufficient memory. Restrict only new admissions, never signal active children or unlock inherited leases to meet a lower slot target. Retain FIFO, dependency and verification protections. Report live notification state separately from unit-tested transitions. See docs/validation/ADAPTIVE_SCHEDULER.md.

0.14.0-dev.12: batch_id explicitly enables a metadata-only private journal. Persist dispatch intent before spawn; journal write failure stops additional dispatch. Recover interrupted records only after acquiring the scheduler lease, and never interpret recorded state as verified liveness or proof that an intended/running action did not occur. No auto-replay, auto-prune, forced worker termination, or storage of command payload/result values. Atomic publication is not a power-loss guarantee. See docs/validation/SCHEDULER_JOURNAL.md.

0.14.0 delivers the tested dev.1–12 scope. Native traditional menu fixture acceptance passed on the final Release rerun; prior failures remain in release validation. Do not imply resident scheduling, automatic recovery/replay, universal cancellation, anti-automation evasion or notarized distribution. See docs/validation/RELEASE_0.14.0.md.

0.14.1-dev.1: schedule-watch is a local read-only metadata stream; process-birth matching is point-in-time identity evidence only. Old journals have no birth proof. Do not infer business completion, safe retry or cancellation from observations, or recover without the scheduler lease. See docs/validation/SCHEDULER_MONITOR.md.

0.14.1-dev.2: only queued tasks before committed dispatch intent may be cancelled. Preserve the control-lock linearization and inherited scheduler lease; never signal active workers or infer retry safety. Explicit archive preserves terminal metadata and duplicate IDs in the new scheduler; old schedulers cannot recognize archived IDs or cancellation states, so do not mix writers or downgrade without a migration. See docs/validation/SCHEDULER_CANCEL_ARCHIVE.md.

0.14.1-dev.3: schedule-serve is an explicitly started local single-stream supervisor, not launchd or a network service. Only in-memory queued plans; preserve submission-time focus binding, per-batch admission lease, bounded FIFO and fail-closed dispatch. Acceptance does not imply durable storage or journal ID reservation. Do not auto-replay or retarget queued work. Output backpressure and filesystem calls are cooperative limits. See docs/validation/SCHEDULER_STREAM.md.

0.14.1: schedule-service is an explicitly launched same-account Unix socket supervisor, with a single bounded connection reader and in-memory FIFO. Stop discards waiting batches but cannot cancel already-dequeued work; preserve journal/lease protections. The optional deterministic post-verified-set-text interval is batch-local and per PID, not a general HID pacing or evasion feature. Never auto-replay, persist raw plans, or claim archive-safe rollback to an older writer. See docs/validation/RELEASE_0.14.1.md.

0.14.2-dev.1: service pause gates admission and dequeue only. Selective queue cancellation is serialized with dequeue, never replays or kills a worker. Default install/rollback must hold both scheduler service and batch leases. The optional launchd helper is explicitly registered and started in the current GUI domain, not a login item or automatic restart mechanism; require stable installed version, private manifest, process identity readiness probe and explicit AX permission. Do not infer AX access from launchctl process status; never change TCC permissions or force restart. See docs/validation/SCHEDULER_LIFECYCLE.md.

0.14.2-rc.1: opt-in named checkpoint stores metadata and normalized plan/binding digests only. Persist intent before dequeue; recover previously queued entries only with exact reattachment and explicit resume. Never replay uncertain/dequeued entries. Preserve old records and downgrade refusal. See docs/validation/SCHEDULER_CHECKPOINT.md and RELEASE_0.14.2_RC1.md.

0.14.2-rc.2: suspend retains checkpointed waiting metadata, not raw payloads; never auto-resume. Offline backup holds cooperating leases and control lock, never alters source records. AX status/admission checks are point-in-time, not authorization guarantees; preserve normal OS permission boundaries. Use per-connection autoreleasepool. See docs/validation/RELEASE_0.14.2_RC2.md.

0.14.2-rc.3: normal handled service termination signals preserve checkpointed waiting metadata; explicit stop retains discard semantics. Backup verification independently enumerates metadata and never opens manifest-supplied paths, restores, or grants retry permission. See docs/SCHEDULER_RECOVERY_GUIDE.md and docs/validation/RELEASE_0.14.2_RC3.md.

0.14.2-rc.4 development: mixed acceptance uses only owned fixtures and bounded batch counts; report absent launchd AX grant as skip/blocker, never as action success. Preserve failed journal evidence, log bounded metadata only and never automatically retry uncertain actions. See docs/validation/RELEASE_0.14.2_RC4_MIXED.md.

RC4 final focused Release evidence: 120-second native mixed test is not an hours-long soak. Never count authorization skips as actual AX operation; retain the stable installation until release gates are met. See docs/validation/RELEASE_0.14.2_RC4.md.

0.14.2-dev.1 development only: file-panel understands the explicit ColumnView structure, with bounded fixed-control discovery and exact provider paths. It can independently verify selection after a provider error; never replay an uncertain setter. Require a separate enabled confirmation and verify destination independently. Strict directory ancestor proof excludes path aliases; do not infer from names. Real AppKit column selection/acceptance passed; real Safari selected the intended file but its confirmation remained disabled, so no upload. Experimental named --via ax-selection requires explicit whole-field replacement; real WebKit multiline acceptance failed. Never describe it as verified background Safari typing. Preserve the 0.14.1 installation until a suitable validated release. See docs/validation/BACKGROUND_SAFARI_CONTROLS.md.

Safari Web Engine Lab is a separate opt-in experimental integration, not a stable XYZLCU upgrade. Restrict it to the owned loopback fixture and explicit user-bound temporary document; no general browser control, credential access, file input, submission, permission bypass or automatic replay. A hidden real WebKit fixture and mocked extension routing are different from a signed, enabled real Safari extension. Never report native callback delivery as business success. Keep experimental code/permissions separate from production apps. See docs/validation/SAFARI_WEB_ENGINE_LAB.md.

Signed lab checkpoint: optional --sign-team uses only an existing local Apple Development identity, with no provisioning updates. Use the SDK async state query after the observed actor callback crash; keep explicit command entry point and structured disabled-state receipts. Registered M6 lab is disabled per official readback. Never automate enablement, expand site scope or claim live Safari background delivery from signed-state tests. See docs/validation/SAFARI_WEB_ENGINE_LAB.md.

The lab --xyzlcu-lab-open-settings command is an explicit one-time setup UI action only. A completed callback is not an authorization or mutation receipt; use separate official state readback. Never auto-enable or grant site permission.

Use the approved transparent XYZLCU artwork in shared Assets/Brand and the lab host/extension. The current M6 checkpoint contains only the verified 64px source and smaller derivatives; do not upscale and mislabel it as a full-resolution source. Import the exact full archive using the read-only validation then explicit apply route. Do not alter stable CLI executable signatures, extension IDs, or website permissions for icon changes.

0.14.2-rc.5 main integration (published opt-in pre-release on 2026-12-09, not stable): retain the current command deadline wrappers and bounded complete array reads when using the M62 active ColumnView implementation. Canonical directory aliases are only used for existing ancestor-directory proof, not to infer an expected file or authorize a different path. Explicit item open must retain exact provider URL, native enabled field/action, ownership and transaction checks; no forcing disabled confirmation, replay, global input or claiming a closed sheet is upload acceptance. The integrated candidate passed native ListView fixture tests; previous ColumnView and Safari evidence is historical and requires separate merged-build verification. MCP doctor is local read-only readiness diagnosis; it does not register tools or alter focus. Stable release tags and installation instructions remain unchanged. See docs/validation/MAIN_INTEGRATION_20261208.md.


Safari Web Engine Lab 0.1.1: verifyText accepts only expected text, never a mutation value or actual field disclosure. Single replacement dispatch with three bounded observations detects short rollback or replaced node; it cannot prove remote persistence. Both operations retain explicit loopback binding, replay cap and no automatic fallback. New signed development build passed signature/resource checks; two registered paths and official state-readback transition were observed, not live Safari acceptance. Do not enlarge site scope or claim production compatibility. See docs/validation/SAFARI_WEB_ENGINE_0.1.1_20261209.md.

Safari Web Engine Lab 0.1.2: native version derives from manifest via lab-version.py; verify both bundle identities/versions and packaged manifest. State receipts include actual host version and system error domain/code only. SFErrorDomain 1 remains an unknown state, never disabled or successful. Do not force removal or election after intermittent readback. See docs/validation/SAFARI_WEB_ENGINE_0.1.2_20261209.md.

Safari Web Engine Lab 0.1.3: repeat only SFErrorDomain 1 discovery reads (maximum four total); never retry native dispatch, reinterpret exhausted state as enabled or bypass explicit authorization. Fresh browser-to-native identity challenge must match nonce, extension ID and actual manifest/native versions before lab binding. Popup version check is read-only, not page authorization. Signed build and tests passed; 5 of 12 actual state observations still unknown. Old registration removal and live transport acceptance remain outstanding. See docs/validation/SAFARI_WEB_ENGINE_0.1.3_20261209.md.

Candidate governance: use main as the integrated source baseline. Consult docs/RELEASE_CANDIDATES.md for published tags, exact source revisions, historical checkpoints, and outstanding acceptance. Run scripts/verify_candidate_baseline.py after fetching the intended release refs; it checks committed source versions and local tag ancestry, not live installation or release acceptance. Never reuse a published core version after changing its release inputs, retag an existing release, treat the independent Lab as part of the installed core, or report an unverified capability as shipped.
