# XYZLCU

[简体中文](README.zh-CN.md) · [User guide](docs/USER_GUIDE.md) · [Stable notes](docs/RELEASE_NOTES_0.14.1.md) · [RC9 notes](docs/RELEASE_NOTES_0.14.2_RC9.md) · [Next steps](docs/TODO.md) · [Codex handoff](codex.md) · [Security](SECURITY.md)

XYZLCU lets a terminal or a Model Context Protocol (MCP) client read and operate one macOS window while you use the mouse in another app. Focus mode uses the selected window's Accessibility controls for background edits, clicks and scrolling. An optional animated border shows which window is selected. Requires macOS 13 or later.

Published opt-in 0.15.0 preview: the independently signed Agent identity probe and opt-in permission guide have compiled on M4 and passed mocked permission-policy checks. Actual independent grants, AX/capture, IPC and production integration are still open. See [probe](Integrations/AgentIdentityProbe/README.md), [backlog](todolist.md) and [handoff](codex.md). The CLI/Core preview is available for isolated QA, not a stable upgrade.

Development 0.15.1-dev.1 on this branch adds a menu-bar Agent control center, dry-run/guide preview, compact `#N` re-check/read-back, and a stable local signing helper. These are not in the published 0.15.0 ZIP. See [Agent control center](Integrations/AgentControlCenter/README.md) and [development notes](docs/validation/AGENT_CONTROL_CENTER_0.15.1_DEV1.md).

Development 0.15.2-dev.1 absorbs capture-invisible overlays, user-takeover guards, loop breaking, six-stage latency telemetry, private window capture, optional session scope, and hybrid-route policy. The `instant` profile now uses 1 ms click/key hold, a 3 ms double-click gap, and a 0 ms drag step. Unpublished; macOS GUI acceptance remains open. See [absorbed upgrade](docs/ABSORBED_UPGRADE.md) and [validation notes](docs/validation/ABSORBED_UPGRADE_0.15.2_DEV1.md).

Development 0.15.3-dev.1 adds complete background `key` / `click` / `scroll` with optional `--unminimize-restore`, on-device Apple Vision OCR, an opt-in Chrome/Electron/Safari DOM bridge, Agent menu-bar controls for Guide / session-scope / takeover / latency, and unified `xyzlcu mobile` Simulator/`adb` commands. Unpublished; Linux policy tests passed, macOS GUI acceptance remains open. See [breakthrough upgrade](docs/BREAKTHROUGH_UPGRADE_0.15.3.md).

## Project status · 2026-12-09

Updated 2026-12-09: the integrated RC9 / independent Lab 0.1.10 combines the M6-2, M6-1 and M4 work; MBP historical branches are already ancestors. Stable 0.14.1 remains recommended. [Unified validation](docs/validation/UNIFIED_RC9_20261209.md).

| Channel | Version | Status |
| --- | --- | --- |
| [Current preview](https://github.com/brandy2015/XYZLCU/releases/tag/v0.15.0) | 0.15.0 | Published and re-downloaded, 228 XCTest, universal CLI/Core; Agent/Lab excluded. [Acceptance](docs/validation/RELEASE_0.15.0_20261215.md) |
| [IPC receipt lifecycle A06](docs/validation/AGENT_IPC_RECEIPT_A06_20261215.md) | 0.15.0-dev.1, isolated process fixture | 228 XCTest, 4 real child-process cases; synthetic identity, production authentication and publication open |
| [IPC transport A06](docs/validation/AGENT_IPC_TRANSPORT_A06_20261215.md) | 0.15.0-dev.1, isolated transport | 220 XCTest, real socketpair framing; cross-process authentication and publication open |
| [IPC admission A06](docs/validation/AGENT_IPC_ADMISSION_A06_20261214.md) | 0.15.0-dev.1, isolated model | 210 XCTest; Swift 6 dual-architecture type checks passed; no live transport or OS peer authentication |
| [Core capture A05](docs/validation/CORE_CAPTURE_PERMISSION_A05_20261214.md) | 0.15.0-dev.1, isolated build | 198 XCTest, 110 selftests, 68 assertions and 25 transport checks passed; actual revocation/Agent permissions open |
| [Agent probe A02/A03](docs/validation/AGENT_PROBE_V5_20261214.md) | 0.15.0 dev.1, isolated QA | Fresh signed v5: 14 signed checks + 1 offscreen source check passed; real permission and visible UI unverified |
| Main integration baseline | 0.14.3 | Rebuilt integrated version-only candidate; distribution verification pending |
| Historical M4 AX verification branch | RC8 source + unpublished patch | 187 XCTest, arm64 Release build, native text 8/8 and deep search 9/9 in Debug and Release; both WebKit multiline gates still fail; no installation |
| Historical M4 Safari Lab receipt candidate | Lab 0.1.6 / native 1.1.6 | Unsigned build; routing 40/40, journal policy 9/9, real disposable WebKit journal/reload 15/15, existing WebKit 32/32, packaged UI 72/72; live Safari extension-origin lifecycle unverified |
| Historical M4 Safari Lab binding candidate | Lab 0.1.7 / native 1.1.7 | 9/9 binding lifecycle, 34/34 actual owned WebKit, 74/74 packaged UI; unsigned build, not installed |
| [Stable release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.1) | 0.14.1 | Universal Release and upgrade checks passed; see release acceptance for scope |
| [Historical pre-release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.9) | 0.14.2-rc.9 | Published 2026-12-09T15:15:11Z; verified universal archive; known Safari multiline failures remain |
| [Previous pre-release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.7) | 0.14.2-rc.7 | Historical scheduler checkpoint release |
| [Historical pre-release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.6) | 0.14.2-rc.6 | Published 2026-12-09; downloaded universal package, signatures and isolated installer regression verified |
| [Historical pre-release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.5) | 0.14.2-rc.5 | Published 2026-12-09; universal archive checksum and signatures verified; Safari multiline acceptance failed |
| [Previous pre-release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.4) | 0.14.2-rc.4 | Historical universal build and 400 mixed AX tasks; launchd AX and extended soak outstanding |
| Independent Safari Lab | 0.1.4 / native 1.1.4 | Signed development build; 31 routing, 32 WebKit, 8 state checks; real visible-tab write/readback passed; hidden-tab page mutation/isolation passed, extension receipt/readback outstanding |
| Independent UI candidate | Lab 0.1.5 / native 1.1.5 | Unsigned build; 64 actual WebKit interface checks; live Safari 0.1.5 unverified |
| Current independent Lab | 0.1.10 / native 1.1.10 | Integrated unsigned build; 74 UI, 48 routing, 43 contract and 20 delivery-policy checks; real Safari pending |
| Platform | macOS 13+ | Universal arm64/x86_64 build; Apple silicon tested; Intel hardware not tested |

2026-12-09 local M4 AX verification: distinguish unknown/foreign PID and unproven window association without relaxing scope; exact UTF-16 comparison, no-op and bounded stable named text readback. Native acceptance passes; actual WebKit multiline still fails on both routes. [Evidence](docs/validation/M4_AX_VERIFICATION_20261209.md).

2026-12-09 diagnostic evidence (integrated into main): the current rc.5 debug build reproduced background multiline WebKit failures with both AXValue and AXSelectedText on independent owned fixtures. This is not a fix or installation. [Regression evidence](docs/validation/BACKGROUND_WEB_TEXT_RC5_20261209.md).

2026-12-09 Safari Web Engine Lab 0.1.1 candidate: independent read-only verification and delayed DOM rollback detection; 27/27 hidden WebKit and 16/16 mocked routing checks, unsigned and signed development builds passed. Still loopback-only; live Safari transport and production multiline editing remain unverified. [Validation](docs/validation/SAFARI_WEB_ENGINE_0.1.1_20261209.md).

2026-12-09 Lab 0.1.2: native version 1.1.2, signed in-place rebuild and exact version verification passed. Official Safari state remains intermittent (3/6 successful, 3/6 SFErrorDomain 1). No production page acceptance. [Diagnostics](docs/validation/SAFARI_WEB_ENGINE_0.1.2_20261209.md).

2026-12-09 Lab 0.1.3: signed native 1.1.3 rebuild, bounded read-only discovery and version challenge; policy 8/8, routing 21/21, hidden WebKit 27/27. Live Safari discovery 7/12, 5 unknown. Old registration and live transport gate remain. [Diagnostics](docs/validation/SAFARI_WEB_ENGINE_0.1.3_20261209.md).

2026-12-09 main integration: both diagnostic and Safari Lab branches merged; 175 core XCTest, native Release build, state policy 8/8, mocked routing 21/21, owned WebKit 27/27 and unsigned Lab 0.1.3 build passed on M6-2. No release or installation; live Safari acceptance remains outstanding. See [integration evidence](docs/validation/MAIN_INTEGRATION_20261209.md).

2026-12-09 RC6 source candidate: require complete AX array observations for panel detachment, compare selection count and identity in one sample, and revalidate the exact file and enabled action before confirmation. The actual destination remains unverified by a sheet-closure receipt. 177 XCTest, both native ListView builds (15/15 each), 110 core checks and 25 transport checks passed. Required ColumnView coverage correctly failed before dispatch because the provider exposed ListView. Source acceptance preceded publication; no installed upgrade was performed. See [RC6 evidence](docs/validation/RELEASE_0.14.2_RC6.md). The pre-release was subsequently published and independently downloaded and verified, with 10/10 malformed-archive checks and isolated installer regression passing. See [distribution verification](docs/validation/RELEASE_0.14.2_RC6_DISTRIBUTION.md).

2026-12-09 RC7: checkpoint admission and state transitions validate the previous and proposed snapshots; reject missing IDs, terminal/uncertain requeue and row identity/digest changes before publication. Existing schema and explicit reattachment remain unchanged. 181 XCTest, both native scheduler fixtures 38/38, universal Release, 110 core checks, 68 protocol assertions and 25 transport checks passed. See [RC7 acceptance](docs/validation/RELEASE_0.14.2_RC7.md).

2026-12-09 Safari Lab 0.1.4: diagnostic native port and nonce-only probe, stricter binding/dispatch receipts, exact LF multiline checks and signed development archive. RC7 still reproduces both AX multiline failures. M6-2 official state was enabled in four queries; actual native callback is delivery-only, browser receipt and actual Safari mutation remain unverified. [Evidence](docs/validation/SAFARI_WEB_ENGINE_0.1.4_20261209.md).

2026-12-09 authorized live Safari follow-up: M6-2's signed Lab 0.1.4 completed real nonce delivery, explicit owned-tab binding, LF multiline replacement and separate exact DOM verification. The independent page reported input/change once each, and ChatGPT remained foreground during verified popup actions. Selected visible tab only; inactive-tab coverage remains outstanding. No production website or AX multiline fix is claimed. [Live evidence](docs/validation/SAFARI_WEB_ENGINE_0.1.4_LIVE_EVIDENCE_20261209.json).

2026-12-09 hidden Safari follow-up: the real hidden target and visible decoy in the same native window passed the two-document before/after page-evidence gates with exact synthetic LF text and one input/change each. The decoy was unchanged. The popup later returned a missing connection, binding and receipt; no separate verify request or replay was issued. Full hidden-tab end-to-end acceptance remains open. [Evidence](docs/validation/SAFARI_WEB_ENGINE_0.1.4_HIDDEN_EVIDENCE_20261209.json).

**Formal release review (2026-12-09): HOLD.** The re-downloaded RC7 universal archive and all ten negative archive checks passed. Existing functional gates remain open; native AX multiline fails, and the independent Lab's hidden-tab receipt/readback remains incomplete. Stable 0.14.1 remains GitHub Latest; no new formal version or installed upgrade. See [stable release readiness](docs/validation/STABLE_RELEASE_READINESS_20261209.md) for scope, cross-device evidence and the publication checklist.

2026-12-09 **UI refresh candidate (RC8 / Lab 0.1.5)**: layered nonactivating focus outline, accessible motion/contrast adaptation, bilingual host and compact light/dark popup. 181 XCTest, 20 actual focus checks and 64 packaged WebKit interface checks passed. The Lab is unsigned and not included in the CLI ZIP; real 0.1.5 Safari acceptance and full stable gates remain open. [Visual evidence, exact scope and reproduction](docs/validation/UI_REFRESH_20261209.md) · [Candidate notes](docs/RELEASE_NOTES_0.14.2_RC8.md).

2026-12-09 M4 local Safari Lab 0.1.6: bounded metadata-only IndexedDB receipt journal, exact receipt validation and historical/in-flight state. No authority restoration or replay; 40 routing, 9 journal policy, 15 actual WKWebView journal/reload, 32 existing WebKit and 72 packaged UI checks passed. Safari extension-origin lifecycle and native AX multiline remain open. [Evidence](docs/validation/SAFARI_WEB_ENGINE_0.1.6_M4_RECEIPTS_20261209.md).

2026-12-09 M4 Safari Lab 0.1.7: bounded explicit binding and exact-token revocation; 9 binding, 40 routing, 9 journal policy, 15 actual database/reload, 34 owned DOM and 74 packaged UI checks passed. Unsigned isolated build; live Safari and native AX multiline remain open. [Evidence](docs/validation/SAFARI_WEB_ENGINE_0.1.7_M4_BINDING_20261209.md).

2026-12-09 M4 scoped press capability: add explicit AX action/enablement evidence to scoped press lists and strict named dispatch preflight. 192 XCTest, native Debug/Release 9/9 each, bounded press 8/8 and deep search 9/9. Real Safari toolbar read-only sample: enabled, action lookup succeeded, AXPress not advertised. Lab 0.1.7 signed and user-enabled, but live binding/write acceptance remains open. No core installation. [Evidence](docs/validation/M4_AX_PRESS_CAPABILITY_20261209.md).

2026-12-09 M4 Safari Lab 0.1.8: strict native request contract and correlated transport-only receipts, read-only CLI validation; 43 cross-runtime, 40 routing, 9 binding, 9 journal policy, 15 actual database, 34 owned DOM and 74 UI checks passed. Unsigned, not installed; real Safari receipt retrieval remains open. [Evidence](docs/validation/SAFARI_WEB_ENGINE_0.1.8_M4_NATIVE_CONTRACT_20261209.md).

2026-12-09 M4 Safari Lab 0.1.9: optional metadata-only native receipt mirror and historical UUID lookup, default disabled. 254 aggregate checks and unsigned build passed. A separate signed Debug mirror build now verifies the exact group entitlement and host-side missing-UUID lookup; both 1.1.7 and 1.1.9 registered, live publication remains unverified, core RC7 unchanged. [Signed evidence](docs/validation/SAFARI_WEB_ENGINE_0.1.9_M4_SIGNED_MIRROR_20261209.md). [Evidence](docs/validation/SAFARI_WEB_ENGINE_0.1.9_M4_RECEIPT_MIRROR_20261209.md).

### What XYZLCU can do today (0.14.1)

XYZLCU is a local macOS CLI/MCP accessibility controller, not a general remote desktop simulator. Named focus sessions use semantic AX operations instead of global mouse/keyboard injection. A session owns one exact document window; distinct application processes can execute concurrently, while writes within the same application process are conservatively serialized.

| Capability | Implemented scope and safeguards | Evidence |
| --- | --- | --- |
| Window discovery and focus | Filter by PID, exact app name or bundle ID; start/status/switch/stop, optional border, stale references and failed switches handled | [User guide](docs/USER_GUIDE.md) |
| Independent agents | Separate named CLI/MCP namespaces, exact window binding, no shared clipboard or input fallback in named mode | [Sessions](docs/validation/INDEPENDENT_AGENT_SESSIONS.md) |
| Window ownership and concurrency | Cooperative exclusive reservation, private atomic records, session/application flocks, typed busy refusals and stale ownership recovery | [Ownership](docs/validation/EXCLUSIVE_WINDOW_OWNERSHIP.md), [contention](docs/validation/AGENT_TRANSACTION_STRESS.md) |
| Text and observation | Live AX tree, compact references, conditional snapshots, exact writable AXValue replacement/insertion and text/caret readback | [User guide](docs/USER_GUIDE.md) |
| Native popups | Exact popup/item, scope/association and enabled-state checks, selected value readback | [Popup validation](docs/validation/SCOPED_NATIVE_POPUP.md) |
| Attached file panels | Inspect, navigate sidebar, expand directories, select proven paths, alternate row selection, cancel or separately confirm a regular non-symlink file; native acceptance is not website upload success | [File panel validation](docs/validation/SCOPED_FILE_PANEL.md) |
| Native tables | Known AXIdentifier, bounded AXRows pages (up to 50), scroll fraction, visible row index plus exact first-cell text and selection readback; duplicate business records require independent identity proof | [512-row fixture](docs/validation/SCOPED_TABLE_ROWS.md) |
| Custom web menus | Already-open labelled group in one AXWebArea, exact enabled button, unique separate old/new state marker and group closure; no production JavaScript injection | [WebKit fixture](docs/validation/SCOPED_WEB_CHOICE.md) |
| Native sliders | Exact AXIdentifier, finite bounds and expected old/new AXValue, readback; same-value no-op; not arbitrary drag-and-drop | [Range controls](docs/validation/SCOPED_RANGE_CONTROLS.md) |
| Async actions | Task UUID and one latest private receipt per namespace; provider return is distinct from business verification; explicit uncertainty acknowledgment requires both gates | [Receipts](docs/validation/AX_WORKER_RECEIPTS.md) |
| Worker exit diagnostics | Worker PID/birth, advisory age and separate lock probes; abnormal exit preserves uncertainty, never forces unlock or blindly replays | [Exit diagnostics](docs/validation/AX_WORKER_EXIT_DIAGNOSTICS.md) |
| AX messaging timeout | Explicit scoped async press accepts 250–10,000 ms; records configured timeout and monotonic provider-call duration; not cancellation or a command deadline | [Release validation](docs/validation/RELEASE_0.13.0.md) |
| Capture and resource management | On-demand window screenshots, full/thumbnail diff baselines committed after successful output; maximum four retained pixel baselines and 96 MiB per process; synchronized frame publication/stop/fail, late-frame rejection, allocation failure cleanup | [Release notes](docs/RELEASE_NOTES_0.13.0.md), [validation](docs/validation/RELEASE_0.13.0.md) |
| Packaging | Paired client/core installer, checksum, upgrade/rollback and reconnect guidance; ad-hoc signed universal binary | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.13.0) |
| MCP readiness | Development command `xyzlcu doctor --mcp`. Reports the core binary and signature, the stdio handshake, one read-only `focus_status` call, and Codex or plugin registration. Exit 1 when the binary or handshake fails. A missing registration exits 0 with a warning. macOS execution of this command is not recorded yet. | [MCP doctor](docs/validation/MCP_DOCTOR.md) |
| Agent control center (dev) | 0.15.1-dev.1 menu-bar app, dry-run/guide, `#N` re-check. Unpublished; macOS UI unverified on this Linux run. | [Development notes](docs/validation/AGENT_CONTROL_CENTER_0.15.1_DEV1.md) |
| Absorbed upgrade (dev) | 0.15.2-dev.1 overlay capture hiding, takeover/loop guards, latency bench, private capture, session scope. Unpublished; Linux policy tests only. | [Absorbed upgrade](docs/ABSORBED_UPGRADE.md) |
| Breakthrough upgrade (dev) | 0.15.3-dev.1 background key/click/scroll, Vision OCR, optional DOM bridge, Agent safety toggles, unified mobile control. Unpublished; Linux policy tests only. | [Breakthrough upgrade](docs/BREAKTHROUGH_UPGRADE_0.15.3.md) |

### Multi-agent quick start

Use a different session name and real window ID for each agent. Replace placeholders using the actual window list. Stop only the binding you created.

```sh
XYZLCU_SESSION=agent-a xyzlcu windows --app com.apple.TextEdit
XYZLCU_SESSION=agent-a xyzlcu focus start --window-id ACTUAL_WINDOW_ID --no-border
XYZLCU_SESSION=agent-a xyzlcu observe
XYZLCU_SESSION=agent-a xyzlcu mcp-config
XYZLCU_SESSION=agent-a xyzlcu focus stop
```

| CLI | Dedicated MCP tool | Purpose |
| --- | --- | --- |
| `focus status` | `focus_status` | Inspect current binding |
| `observe` | `observe` | Read live controls |
| `file-panel` | `file_panel` | Inspect and operate a proven attached panel |
| `table-rows` | `table_rows` | Page, scroll or select native table rows |
| `web-choice` | `web_choice` | Choose an exact group item and verify state |
| `range-control` | `range_control` | Inspect or set a native slider |
| `press --async --ax-timeout-ms 250` | `press` (`async: true`, `ax_timeout_ms: 250`) | Optional explicit scoped AX message timeout |
| `worker-status TASK_UUID` | `worker_status` | Inspect retained async result |
| `worker-ack TASK_UUID --accept-uncertainty` | CLI | Acknowledge uncertainty after separate target inspection; not success or replay permission |

See the linked contracts for required identifiers and parameters before sending actions. Never guess IDs, force a disabled control, steal another agent's binding, or infer that a timeout means no action occurred.

### Validation and performance

All figures are recorded fixture tests on Apple silicon, not production service guarantees.

| Test | Actual recorded result |
| --- | --- |
| [0.13.0 release regression](docs/validation/RELEASE_0.13.0.md) | 222 passed, 2 external desktop/pointer checks skipped, 0 failed (115 Swift unit + 107 passing integration checks); CLI/MCP focus policy passed separately |
| [0.14.0 release acceptance](docs/validation/RELEASE_0.14.0.md) | 152 unit tests; 22 GUI suites, 264 passing and 17 skipped checks after replacing the menu run; selftest and menu failures corrected/retested, see staged build evidence |
| [0.14.1 release acceptance](docs/validation/RELEASE_0.14.1.md) | 157 unit tests, 293 GUI checks across 22 suites, zero skipped/failed in final suite runs; actual signed-pair upgrade/rollback passed |
| [20-client contention](docs/validation/AGENT_TRANSACTION_STRESS.md) | 60 claims, 40 verified writes across two native processes/four windows |
| [50-client bounded soak](docs/validation/AGENT_SCALE_SOAK.md) | 39/39 checks; 200 claims (8 admitted, 192 refused); 400/400 independently verified writes, 423 typed busy denials, 50/50 namespace cleanup, 45.20 s stress phase |
| [50-client CLI latency](docs/validation/AGENT_SCALE_SOAK.md) | P95 focus start 731.64 ms, set-text 190.09 ms, status 57.52 ms, stop 14.32 ms; includes command overhead and contention |
| [Async timeout](docs/validation/RELEASE_0.13.0.md) | Configured 250 ms, observed 255.02 ms and AX -25204; recipient subsequently completed once, repeat blocked |
| [Capture lifecycle](docs/validation/RELEASE_0.13.0.md) | Five pixel-budget and five frame-state tests; 1,000 concurrent state operations; diff retry passed |

The 50-client test is not 50 independent applications or a 24-hour soak. Recipient RSS sampling is not controller heap measurement. The 96 MiB budget covers retained decoded baseline pixels only.

### File-panel fix candidate (not in the published release)

| Capability | Actual validation |
| --- | --- |
| Multi-column ColumnView | Proven selected ancestor chain, unique active file column and exact provider paths. Native fixture passed. |
| Explicit native file-item open | `file-panel --open-path PATH` / MCP `open_path`; no forced disabled confirmation or global input. Exact fixture file acceptance and file-type rejection verified. |
| Safari upload | One 8-bit JPEG accepted by App Store Connect while Safari was already frontmost; screenshot persistence verified after reload. The original 16-bit PNG attempt failed. Fully background Safari acceptance and the precise cause of the difference remain unverified. |

See the [M62 validation record](docs/validation/M62_FILE_PANEL_FOLLOWUP_20261207.md). The public v0.13.0 installation package remains unchanged.

### 0.14.0 delivered capabilities and development history

| Milestone | Status | Scope / evidence |
| --- | --- | --- |
| MCP stdio input framing | Implemented in dev.1 | 1 MiB per LF-delimited input, 16 KiB reads; discard oversized lines, reject invalid UTF-8 and incomplete EOF, recover next request; 120 unit tests and 1,000 ordered pings passed. [Validation](https://github.com/brandy2015/XYZLCU/blob/e5f3304e73943e39d183e1516196a950a5b18777/docs/validation/BOUNDED_MCP_FRAMING.md) |
| AX observation budget | Implemented in dev.2 | Up to 256 children per node, 2,500 discovery nodes and 5,000 compact nodes, deduplication before scheduling. `resourcePartial` marks incomplete results and suppresses unchanged snapshot claims. 122 unit tests, 9/9 wide-view checks, 9 focus-read checks passed/1 skipped. [Validation](https://github.com/brandy2015/XYZLCU/blob/e5f3304e73943e39d183e1516196a950a5b18777/docs/validation/BOUNDED_AX_OBSERVATION.md) |
| Async AX path budget | Implemented in dev.3 | 20,000 distinct scheduled nodes, 1,024 children per parent, 64 indices; worker reads one exact child per step. 125 unit tests, 32 agent-session and 4 over-width checks passed, 2 pointer comparisons skipped. [Validation](https://github.com/brandy2015/XYZLCU/blob/26759418c9060914daba0382785176b54bff6abb/docs/validation/BOUNDED_ASYNC_AX_PATH.md) |
| Scoped press search budget | Implemented in dev.4 | 12,000 main nodes, 2,048 children per parent, 100 descendant caption nodes per candidate and 24,000 cumulative caption admissions; refuse incomplete search. 128 unit and 78 integration checks passed, zero failed/skipped; real 2,100-button fixture. [Validation](https://github.com/brandy2015/XYZLCU/blob/d7a270e8d3b796645439d6b2845a25d90bbd1d75/docs/validation/BOUNDED_SCOPED_PRESS_SEARCH.md) |
| Scoped native popup search budget | dev.5 candidate | Initial candidate and window-menu discovery: 12,000 nodes per search, 2,048 children per parent; menu-item search: 1,024 node admissions. 129 unit and 6 boundary integration checks passed; actual choice blocked by uncertain input activity. [Validation](https://github.com/brandy2015/XYZLCU/blob/c2d10b0ca0b77589b16fcb543303deb138621d1e/docs/validation/BOUNDED_SCOPED_POPUP_SEARCH.md) |
| Scoped scroll search and write protection | Implemented in dev.6 | 12,000 nodes per main search, 2,048 children per parent; coordinate fallback 1,200 nodes/20 levels; both axes planned before dispatch, finite values, live identity check and readback. 132 unit, 8 scroll, 8 press, 6 popup-boundary and 7 native popup checks passed. [Validation](https://github.com/brandy2015/XYZLCU/blob/a94490f89a1d2a27cca36f157a1e062268f951d8/docs/validation/BOUNDED_SCOPED_SCROLL_SEARCH.md) |
| Legacy AX find, menu and full dump budgets | dev.7 candidate | Find: 20,000 nodes, 2,048 children per parent; menu: 6,000 nodes, 32 path levels, 8 KiB; dump: 3,000 nodes, depth 64, explicit partial marker. 134 unit tests passed; final legacy AX fixture 7 passed/1 skipped. Native menu dispatch later passed the 0.14.0 release rerun. [Validation](https://github.com/brandy2015/XYZLCU/blob/c718ab2f96e26a8e80c57c1e7fe26742d8ae5e8d/docs/validation/BOUNDED_LEGACY_AX.md) |
| Transport deadline and no replay | dev.8 first stage | C/Swift monotonic socket budget, reject expired request before execution, no fallback on malformed reply, CLI/MCP between-step budget; 134 unit and 15 targeted checks passed. [Report](https://github.com/brandy2015/XYZLCU/blob/9644312fae3c2ad9e3fad45cac34a00c4d365a89/docs/validation/TRANSPORT_DEADLINE.md) |
| Cooperative command deadline | dev.8.1 candidate | Inherited monotonic wire deadline; covered scoped AX writes, worker launch and selected searches/waits; 136 unit, 25 transport/command/batch checks, 78 GUI fixture checks passed, 3 skipped. No forced cancellation of synchronous AX IPC. [Report](https://github.com/brandy2015/XYZLCU/blob/bc252f65db6f14efd261597683f7cb4ce685b6df/docs/validation/COMMAND_DEADLINE.md) |
| Remaining AX mutation dispatch | dev.8.2 candidate | All direct AX action/value calls in core route through pre-dispatch deadline wrappers; explicit unsupported only for optional fallback, no PID-to-paste replay, paired releases remain policy-checked. 138 unit tests, 25 transport checks on Debug and Release, 20-client stress passed. [Report](https://github.com/brandy2015/XYZLCU/blob/a204022f8505572d45c222293a121e7515a6b93a/docs/validation/REMAINING_AX_DISPATCH.md) |
| Deep observation and search budgets | dev.8.3 candidate | Bounded deep search/text presence, window resolution, coordinate fallback and fingerprint sampling; incomplete search cannot prove absence. 138 unit, 25 transport and 76 GUI checks passed. [Report](https://github.com/brandy2015/XYZLCU/blob/2cbef089747d0ed109486ad152264fe6c236a9f8/docs/validation/BOUNDED_DEEP_OBSERVATION.md) |
| Opt-in isolated focused wait-text | dev.8.4 candidate | Standalone daemon read in a disposable subprocess, 100...10000 ms budget and 1 MiB combined output cap. Actual 600 ms stalled-provider test returned in 606.59 ms; next version query 53.11 ms. [Report](https://github.com/brandy2015/XYZLCU/blob/71789da709bf4440ea440bf931a6b2cdeee4644c/docs/validation/ISOLATED_WAIT_TEXT.md) |
| Additional isolated read routes | dev.8.5 candidate | Explicit focused find, value and selector wait use the same bounded read worker. No cached references or menu scope. 141 unit, 50 transport/routing and 33 GUI checks passed, one pointer skip. [Report](https://github.com/brandy2015/XYZLCU/blob/0e957d6e86e9fab025ff2b687976e0b661039bf3/docs/validation/ISOLATED_READ_ROUTES.md) |
| Named-agent batch scheduler | dev.9 foundation | Standalone schedule JSON plan, 32 tasks, 1–4 workers, per-PID FIFO, cross-PID concurrency, inherited lease across supervisor deadline. Read routes and exact set-text only. 144 unit, 50 transport/routing, 61 GUI checks passed. [Report](https://github.com/brandy2015/XYZLCU/blob/1e63f2045c121698340899a73a72dd7ae3fa3919/docs/validation/SCHEDULER_FOUNDATION.md) |
| Scheduler priority and dependency graph | dev.10 candidate | Priority 0–9, explicit dependency DAG plus implicit per-PID FIFO, preflight cycle rejection, transitive failure propagation and blockedBy IDs. 146 unit, 50 transport/routing, 63 GUI checks passed, 2 pointer skips. [Report](https://github.com/brandy2015/XYZLCU/blob/2984f68e0c8404f27d28b3cd26631f284727eae6/docs/validation/SCHEDULER_DAG.md) |
| Adaptive scheduler admission | dev.11 candidate | Opt-in adaptive policy, CPU sampling and memory-pressure notifications, bounded slots with hysteresis, non-preemptive backpressure. 149 unit, 50 transport/routing and 66 GUI checks passed. [Report](https://github.com/brandy2015/XYZLCU/blob/79a9378cbdc422a9bad57f122908ff84cb566372/docs/validation/ADAPTIVE_SCHEDULER.md) |
| Scheduler metadata journal | dev.12 candidate | Opt-in batch_id, private atomic snapshots, status/history/recover commands, no replay, 128-record cap. 152 unit, 50 transport/routing, 69 GUI checks passed. [Report](https://github.com/brandy2015/XYZLCU/blob/aee7286bfb9c19a306f3ccd892b88d45b1bd5d5d/docs/validation/SCHEDULER_JOURNAL.md) |
| End-to-end execution budgets | Planned | Deadline-aware phases, timeout diagnostics and safe recovery; no provider cancellation guarantee |
| Resident task scheduler | Planned | Persistent queue, verified liveness and safe cancellation before dispatch; standalone batch scheduler already delivered |
| MCP transport hardening | Planned | Daemon socket framing, slow/incomplete sender handling and schema/connection recovery |
| Native control center | Planned | SwiftUI session/task/resource/permission/log management; does not replace CLI/MCP |
| Human-interaction compatibility | Planned (P1) | Response-aware click pacing, paired events, per-app rate limits and human handoff on restrictions; see [TODO](docs/TODO.md#待开发交互兼容性与操作节奏) |
| App-specific adapters | Planned | Dynamic web forms, Safari/Finder/Xcode/Chrome compatibility, provider-supported semantic reordering |
| Resource and release validation | Planned | TSan, Instruments, long-run capture/MCP/AX tests, Intel runtime verification, Developer ID notarization and signed update validation |

0.14.0 included the delivered dev.1–12 bounded searches, transport/read isolation, standalone batch scheduler, priority/DAG, adaptive admission and metadata history recovery. Resident scheduling, additional interaction pacing and general IPC cancellation remain unimplemented; see [release acceptance](docs/validation/RELEASE_0.14.0.md).

### Boundaries and roadmap

Named sessions are cooperative same-account isolation, not a macOS sandbox or universal control over other clients. Providers can activate themselves or continue work after returning an error. Only typed pre-dispatch busy failures may be considered for bounded retry after rechecking identity. A receipt, free lock, elapsed timeout or acknowledgment does not prove business completion or nonexecution. Arbitrary drag/drop, all web widgets, universal cancellation, the disabled Safari upload confirmation, complete race/leak freedom and Intel runtime validation are not delivered. The release is ad-hoc signed, not notarized. AX budgets are route-specific and do not bound overall RSS, and a partial projection cannot prove absence or uniqueness. The compact CLI option/app-hint parsing issue remains recorded.

Proposed longer-term sequence: 0.14.x stability and scheduler foundations → 0.15.x application adapters → 0.16.x recoverable workflows → 1.0 mature management, signed distribution and broader validation. These are engineering targets, not release promises.

## Try it in an AI chat

For first-time setup, choose your assistant in the [quickstart for Codex, Claude and Cursor](docs/AGENT_QUICKSTART.md).

If XYZLCU is already connected, you can check its status directly in the chat.

> Call XYZLCU’s `focus_status` tool and tell me whether a window is already selected.

## 0.14.1 local multi-client scheduler

Explicitly run `xyzlcu schedule-service`; other terminals can use the bundled `python3 scheduler_client.py status`, `submit plan.json`, or `stop`. Plans require a unique batch_id. Optional interaction_interval_ms (0–5000) controls the same-PID delay after verified exact text replacement. Stop discards waiting batches, not the already-dequeued batch; use schedule-cancel for eligible pending tasks inside that batch. In-memory queue, no replay. See [release acceptance](docs/validation/RELEASE_0.14.1.md).

## Install or upgrade

### Latest opt-in pre-release: 0.14.2-rc.9

[Universal ZIP](https://github.com/brandy2015/XYZLCU/releases/download/v0.14.2-rc.9/xyzlcu-v0.14.2-rc.9-macos-universal.zip) · [SHA256SUMS](https://github.com/brandy2015/XYZLCU/releases/download/v0.14.2-rc.9/SHA256SUMS)

Published 2026-12-09 15:15:11 UTC. The archive is 2,242,987 bytes; SHA-256: `4b2183f1c40dbc6161d11c6e6db71298463381ee3c40c0e8b712bf3a3aabda21`. Keep both downloads together. Finish active tasks, disconnect idle MCP clients and stop idle XYZLCU services normally before replacing the installed pair. Do not force-stop active writers or delete checkpoints. If the checksum check fails, stop installation.

    shasum -a 256 -c SHA256SUMS
    unzip xyzlcu-v0.14.2-rc.9-macos-universal.zip
    cd xyzlcu-v0.14.2-rc.9-macos-universal
    python3 install_pair.py --from-build .
    export PATH="$HOME/.local/bin:$PATH"
    xyzlcu --client-version
    xyzlcu --version
    xyzlcu doctor --mcp

Expected client and core versions: `xyzlcu-client 0.14.2-rc.9` and `xyzlcu 0.14.2-rc.9`. Reconnect MCP after installation. For rollback, use `python3 install_pair.py --rollback` from the extracted directory with the same installation prefix, only if a complete prior pair and compatible scheduler metadata exist. Keep backups; a downgrade refusal is not a reason to delete state. RC9 is ad-hoc signed, not notarized; Intel runtime remains untested. Safari Lab 0.1.10 is independent source and unsigned build, not in the CLI ZIP. Both native Safari multiline routes still fail. [Integrated validation](docs/validation/UNIFIED_RC9_20261209.md).

### Recommended stable: 0.14.1

On the repository’s **Releases** page, open **v0.14.1 → Assets**. Download both `xyzlcu-v0.14.1-macos-universal.zip` and `SHA256SUMS` into the same folder. The ZIP contains Apple silicon and Intel binaries; Intel runtime verification is pending. You need Python 3 for installation.

Open Terminal in the folder containing both downloads. Check the ZIP before extracting it.

```sh
shasum -a 256 -c SHA256SUMS
```

Continue when you see `xyzlcu-v0.14.1-macos-universal.zip: OK`. If the check fails, download both files from the same release again.

```sh
unzip xyzlcu-v0.14.1-macos-universal.zip
cd xyzlcu-v0.14.1-macos-universal
python3 install_pair.py --from-build .
export PATH="$HOME/.local/bin:$PATH"
xyzlcu --version
```

The expected output is `xyzlcu 0.14.1`. The installer checks the client and core executables and installs them together. The `export` line applies to this terminal session. To use the short command in future zsh sessions, add that line once to `~/.zshrc`, or use `"$HOME/.local/bin/xyzlcu"` as the command.

Upgrading uses the same installer. To restore the previous complete installation, run `python3 install_pair.py --rollback` from the extracted folder. Reconnect existing MCP sessions after an upgrade or rollback. A running daemon may also need a restart.

To build from source, install the macOS command-line build tools and run `./build.sh --install` from the matching checkout. For a project-local build, use `./build.sh` and run `./build/xyzlcu`. The source checkout also provides `./build.sh --rollback`.

## Try one window in Terminal

1. In TextEdit, create a blank document with **File → New** and leave it as TextEdit’s frontmost document. Switch back to Terminal. These first two commands only read the Accessibility status and list TextEdit’s visible windows.

   ```sh
   xyzlcu check --permission accessibility
   xyzlcu windows --app com.apple.TextEdit
   ```

2. Look for `"accessibility": true`. If it is false, enable Accessibility for the app named in `responsibleProcessInfo` under **System Settings → Privacy & Security → Accessibility**, then repeat the check in the same terminal. Accessibility is the only grant this text example needs.

3. Select TextEdit’s frontmost document and read its controls. For a specific document when several are open, append `--window-id N` to the start command, replacing `N` with the document’s `id` from step 1.

   ```sh
   xyzlcu focus start --app com.apple.TextEdit
   xyzlcu focus status
   xyzlcu observe
   ```

4. Confirm that the selected window is your blank document. The status should report `"active": true` and `"available": true`. The border marks the selected document when available. The next command replaces the text area’s contents. To finish after the read-only trial, skip directly to `xyzlcu focus stop`.

   ```sh
   xyzlcu set-text --role AXTextArea "Meeting at 3 PM"
   xyzlcu focus stop
   ```

The blank document should now contain the example text. Stopping releases the window and removes its border. In this demo, XYZLCU edits two open documents by switching the same focus session between them.

![XYZLCU writes a meeting time in the left document, switches the border to the right document, and updates its task](docs/focus-demo.gif)

While focus is active, you can switch to another app and keep using your mouse. To move XYZLCU to a second document, run `xyzlcu focus switch --window-id N` before stopping focus. Use a real ID from the window list. A failed switch keeps the previous selection. After switching, run `xyzlcu ax --compact` again if you use numbered control references.

**Introduced in 0.12.2.** Both the CLI and MCP `windows` tool filter by PID, exact app name or bundle ID. `windows` without a filter lists windows across apps. The violet and mint border follows the selected window, clips where other windows cover it and respects Reduce Motion. If the border cannot start, the window stays selected and `focus status` reports `borderStatus` as `unavailable`. Add `--no-border` to `focus start` to disable it.

## Connect an MCP client

From the terminal in which `xyzlcu --version` succeeded, run the following command.

```sh
xyzlcu mcp-config
```

This prints the configuration for a local stdio MCP server. For clients that accept `mcpServers` JSON, merge the `xyzlcu` entry into the existing server list. In a client with separate fields, choose **stdio**, name the server `xyzlcu`, copy the generated absolute `command` path and set the single argument to `mcp`. Reconnect the client. Run these tools in that client, using the real window ID from `windows` and a blank TextEdit document for the edit.

| Tool | Arguments | Result |
| --- | --- | --- |
| `check` | `{"permission":"accessibility"}` | Identifies the host for this client and checks its access. |
| `windows` | `{"app":"com.apple.TextEdit"}` | Lists the visible windows belonging to TextEdit. |
| `focus` | `{"action":"start","window_id":123}` | Selects the document and starts its border. |
| `focus_status` | `{}` | Reads the current selection and border state. |
| `observe` | `{"snapshot":true}` | Reads the visible controls and returns a comparison token when available. |
| `set_text` | `{"role":"AXTextArea","text":"Meeting at 3 PM"}` | Replaces the text in the selected document. |
| `focus` | `{"action":"stop"}` | Releases the selection. |

Use `{"action":"start"}` with `focus` to select the frontmost app's frontmost normal window, or `{"action":"switch","window_id":456}` to switch to another visible window. For repeated reads, pass the previous token in `observe` as `{"since":"TOKEN"}`. XYZLCU reads the live tree each time and can omit the repeated summary. Some Chrome and Electron apps expose web controls on demand. The focus response reports the result in `webAccessibility` when applicable.

## Check MCP readiness

On the Mac where the client runs, after `xyzlcu --version` succeeds:

```sh
xyzlcu doctor --mcp
```

The command prints one JSON report and the same summary on standard error. The layers are `binary`, `mcp`, `tool`, and `registration`.

| Layer | What it tells you |
| --- | --- |
| `binary` | The core it will probe. When `.xyzlcu-install/active/xyzlcu-core` is next to the running binary, that file is used. The report includes the version and an ad-hoc signature when `codesign` reports one. |
| `mcp` | A stdio child accepted `initialize` for `2024-11-05`, `2025-03-26`, and `2025-06-18`, answered `ping`, and returned `tools/list`. |
| `tool` | Read-only `focus_status` completed. The probe does not start, switch, or stop focus, and it does not use the shared daemon. |
| `registration` | Whether `xyzlcu` is present and enabled in `~/.codex/config.toml`, `~/.agents/plugins/marketplace.json`, or `~/.codex/plugins/`. |

Exit 1 means the binary could not be run, the handshake failed, or `focus_status` failed. Exit 0 with `registration.status` of `warn` means the server answered and the client entry is missing or disabled. `sessionTypeDetected` is false: ChatGPT Instant and High chats do not execute local MCP. Use Codex, local Work, or a Secure MCP Tunnel when the chat must call xyzlcu. Build and test steps are in the [MCP doctor note](docs/validation/MCP_DOCTOR.md).

## Permissions

Check the permission from the client that will perform the operation. macOS can attribute access to a terminal, an MCP client or the host that launched a daemon. The `responsibleProcessInfo` field identifies which app to look for in **System Settings → Privacy & Security**.

| Operation | Check in the terminal | MCP `check` arguments |
| --- | --- | --- |
| Inspect controls or edit text | `xyzlcu check --permission accessibility` | `{"permission":"accessibility"}` |
| Capture a window | `xyzlcu check --permission screen-recording` | `{"permission":"screen-recording"}` |
| Listen for input during recording | `xyzlcu check --permission input-monitoring` | `{"permission":"input-monitoring"}` |

Both `check` and bare `request` read the current status. In an unlocked session, run a command such as `xyzlcu request --permission accessibility` to request one missing permission explicitly. In a focused or background session, follow `settingsGuidance` to the appropriate settings pane, then check again from the original client. The selected window stays bound. Some MCP clients separately ask for confirmation before running a tool.

Local builds use ad-hoc signing by default. If you already use a persistent signing identity, set `XYZLCU_CODESIGN_IDENTITY` when building. A change of signing identity, installation layout or host may prompt macOS to reassess existing grants.

## Window capture and compatibility

To capture one document, select it with `xyzlcu lock --pid PID --window-id N`, run `xyzlcu screenshot --out window.png`, then `xyzlcu unlock`. Supply the PID and window ID returned by `windows`. A capture-only lock can use the host's Screen Recording grant even if it reports `axWindow: false`. Screenshots are captured on demand. Set `XYZLCU_PREWARM=1` before starting the daemon to opt in to capture prewarming.

Focus requires a visible window and controls that support the requested Accessibility action. An app can bring itself forward in response to an action. Ordinary locks use Accessibility or process-targeted input. Unlocked global input needs explicit authorization or an explicit target verified as frontmost. `--assert-no-contention` compares pointer and foreground snapshots before and after a command. A process or its windows may still change between observations. See the [security model](SECURITY.md).

The separate practical capture interface requires macOS 14.2 or later, a Screen Recording grant and a binding from a trusted caller. It checks the window owner and frame before and after capture. `capabilities --json`, `identity-observe` and `identity-check` expose process diagnostics. Ordinary focus, input and screenshots use their own interfaces. See the [practical capture contract](docs/IDENTITY_PROOF_PRACTICAL.md).

## Verification and history

Run `./scripts/unit_test.sh` for the deterministic tests. After building, run `./scripts/selftest.sh` for CLI and MCP checks, including `xyzlcu doctor --mcp`. The following integration checks use temporary test windows. Run them from the host whose permissions you intend to verify.

```sh
python3 -B scripts/identity_integration_test.py build/xyzlcu-core --focus
python3 -B scripts/identity_integration_test.py build/xyzlcu-core --lock-capture
```

Earlier paired measurements used a 144-button window and 16 timed MCP requests per build per case. From 0.12.0 to 0.12.1, median `wait_text` time fell from 5.54 to 1.54 ms for an early label and from 16.64 to 7.53 ms for a late label. To compare two builds on your own system, run `python3 -B scripts/identity_integration_test.py /path/to/older/xyzlcu-core --text-wait-perf build/xyzlcu-core build/text-wait-results.json`. See the [changelog](CHANGELOG.md) and [contribution guide](CONTRIBUTING.md).

For window selection, everyday commands, and help interpreting errors, see the [user guide](docs/USER_GUIDE.md).

XYZLCU is an independent implementation inspired by [LCU](https://github.com/amontlabs/lcu). See the [license](LICENSE).

## Integrated historical development: background Safari controls (0.14.2-dev.1)

The former development branch, now integrated in main, recognizes attached ColumnView file panels, verifies exact provider file URLs and independently checks selection when AX returns an error. Native AppKit column-mode acceptance passed 11 checks and 158 Swift tests passed. Real Safari selected the intended file, but the confirmation button remained disabled; the attempted upload was cancelled. Experimental explicit AX selection text replacement failed real WebKit multiline readback (6 passed, 1 failed). Not a stable release or a general background Safari upload/typing solution. No installed upgrade. See [actual validation](docs/validation/BACKGROUND_SAFARI_CONTROLS.md).

## Integrated independent Safari Web Engine Lab (historical 0.1.0–0.1.3 checkpoints; current 0.1.10 above)

The isolated loopback-only lab adds a documented Safari Web Extension/native messaging prototype and verified WebKit text replacement. Hidden real WKWebView tests: 18/18; mocked background routing: 14/14; unsigned arm64 Swift 6 host/extension compilation succeeded. At the original 0.1.0 checkpoint these acceptance steps were unverified; later signed checkpoints are documented above. Native delivery and inactive-tab acceptance remain outstanding. No production website or file-upload access. See [lab instructions](Integrations/SafariWebEngine/README.md) and [validation](docs/validation/SAFARI_WEB_ENGINE_LAB.md).

Signed M6 lab checkpoint: optional local Apple Development signing, sandboxed hardened host and extension, registration and official disabled-state readback verified. Fixed the Swift 6 callback executor crash with the official async state API. User enablement and real Safari background delivery remain pending. Stable XYZLCU 0.14.1 is unchanged.

The signed lab now supports --xyzlcu-lab-open-settings for explicit one-time setup. Actual M6 Safari Extensions UI showed the lab entry; it remains disabled until the user enables it.

The signed M6 Safari lab now uses the approved transparent XYZLCU glass-window icon; actual Safari Settings list/detail appearance and preserved enabled state were verified. Current checked-in resources are the small-icon checkpoint, not the full-resolution master. See [brand resources](Assets/Brand/README.md).

### Main integration capability boundary

| Development capability | Current integration evidence |
| --- | --- |
| Scheduler queue lifecycle and checkpoint recovery | 38 owned-fixture checks passed; no live production service registration or migration |
| MCP readiness doctor | Unit and real isolated CLI/MCP tests passed; no focus or real client configuration changes |
| Attached file panel | 14 native ListView fixture checks passed. ColumnView / explicit item-open acceptance from earlier branches remains historical evidence; merged version requires separate validation |
| Safari Web Engine Lab | 0.1.3: 8/8 policy, 21/21 mock routing, 27/27 owned WebKit checks and independent build passed. Live Safari transport remains unverified |
