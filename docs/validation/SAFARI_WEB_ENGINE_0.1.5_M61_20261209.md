# Safari Web Engine Lab 0.1.5 — M6-1 session receipt checkpoint

Date: 2026-12-09. Base: 0f28170b5dbbfa1eda535153bc90c6eab064d7e8. Development branch: fix/safari-lab-session-receipts-20261209. Core and client remain the installed published pre-release 0.14.2-rc.7.

## Scope and implementation

The 0.1.4 hidden-target fixture on M6-2 showed a page mutation, but the popup later lost its connection, binding and receipt. Manifest V3 background pages can be unloaded. This motivates a narrowly scoped receipt journal, not a proven diagnosis of every disconnect.

- Declare the existing background page nonpersistent explicitly. Add only the storage permission to nativeMessaging; host access remains exactly http://127.0.0.1/*. Use Safari 16.4+ browser.storage.session, not storage.local, disk storage, keepalive, automatic reconnect, or a restored authorization.
- Retain at most 128 metadata records, with a ten-minute lifetime from admission. Display at most eight recent records. Store only request UUID, operation, timestamps, phase, and a validated six-field result. Never persist target tab/window ID, URL, field ID, document token, actual/expected text or binding.
- Require journal preparation and complete ordered metadata readback before native page dispatch. Recheck exact tab identity and port/binding after storage IPC. Unavailable storage, full unexpired journal, duplicate UUID, malformed or incomplete evidence and a backward clock jump refuse admission. The journal is bounded to the browser session and time window; it is not a permanent replay ledger.
- Complete the entry only with a typed matching receipt. If completion cannot be proven, report uncertainty. A recovered prepared record means a possible prior dispatch, never evidence of no side effect. An explicitly new binding and a fresh verifyText request can independently compare the current DOM; neither replays nor erases an uncertain write.
- Each completed historical record is a past observation, not evidence of a current binding, current value, server persistence or business success. Browser lifecycle can interrupt a write before its receipt is committed. The storage calls are asynchronous; no absolute storage-IPC deadline or cross-context transactional guarantee is claimed.

Apple references:
- https://developer.apple.com/documentation/safariservices/optimizing-your-web-extension-for-safari
- https://developer.apple.com/documentation/safariservices/assessing-your-safari-web-extension-s-browser-compatibility
- https://developer.apple.com/videos/play/wwdc2023/10119/

## Actual M6-1 verification

| Check | Result |
| --- | --- |
| Mocked browser routing, including simulated background reload with session storage retained | 44/44 |
| Real hidden WKWebView fixture | 32/32 |
| Swift state-read policy | 8/8 |
| Two-document fixture synthetic HTTP selftest | Passed, not a live Safari test |
| Apple Development in-place build, Swift 6, arm64 | BUILD SUCCEEDED |
| Host/extension identifiers, native 1.1.5, manifest 0.1.5, exact packaged resources | Passed |
| Strict deep code signature, sandbox, Hardened Runtime, loopback scope | Passed |
| Actual official Safari extension state | 2/4 enabled, 2/4 unknown (SFErrorDomain 1 after four attempts each) |
| Real Safari 0.1.5 session-storage recovery, bound mutation and separate verification | Not run |
| Production website compatibility, App Store Connect writes | Not run |

The 13 additional routing checks cover metadata-only journal storage, fresh mocked background context retaining browser-session storage without restoring port/binding, duplicate UUID refusal, unavailable session storage, read/write/readback errors, corruption and incomplete readback, revoke during storage IPC, concurrent busy receipt isolation, malformed content receipt, missing completion and fresh read-only verification, backward clock and capacity/expiry. These tests do not establish that Safari's actual background context survives or that its actual storage implementation will retain a particular receipt.

The previously registered development path was reused; no third development copy was intentionally registered. The old 0.1.4 signed bundle was archived and its ZIP tested. SHA-256: 10f2688f5b8431e3e92ea92b2d30e764216917ae31285ce9fd761b1dd4eda83d. Local build evidence: build/qa-015-m61/signed-build.log and status.json.

Two PluginKit paths still exist: old 0.1.0/native 1.0 and new 0.1.5/native 1.1.5. Verified both bundle identities and strict signatures, plus the existing 0.1.0 rollback ZIP and checksum. In Safari Extensions settings the selected detail explicitly showed 0.1.0 and exactly one standard Uninstall control. One normal AXPress on that control was dispatched; foreground and pointer stayed unchanged. Independent settings and registration observations still showed both extensions and both app paths existed. No successful uninstall is claimed, no second dispatch, forced removal, election change or permission grant was performed. Both named inspection sessions were released.

## Remaining gates

1. Resolve the old development-copy ambiguity through the normal supported lifecycle; retain the current signed copy and verified backup. Do not force elections or retry an uncertain uninstall.
2. Verify actual Safari 0.1.5 identity, official state and session storage. The owner must explicitly authorize only the disposable local fixture.
3. Repeat the actual two-document hidden-tab test: one mutation, matching original UUID journal evidence, independent DOM and decoy evidence; if the context was unloaded, inspect the historical record, and only with a new explicit binding send a fresh read-only verification. Do not restore old authority or replay an uncertain mutation.
4. Production editing is a separate compatibility and authorization question. Keep the existing failed AX multiline regression visible. No stable promotion, CLI release or source merge into main.

XYZShare remains unchanged. The inspected M6-1 execution environment has no populated conventional App Store Connect API configuration variables and no asc CLI on PATH; this limited observation does not prove no API key exists elsewhere. Use a separately authorized official API integration only after its role and scope are established. No credential content was read, no API request or App Store review submission was made.


## Normal old-copy removal follow-up (M6-1, 2026-12-09)

After the owner's approval of the cleanup plan, read back the existing Safari Settings window and exact old/new bundle paths. The previous normal Uninstall button dispatch had not removed either package; no pending confirmation was observed. The 0.1.0 rollback ZIP checksum and integrity passed, and the old app/extension executable, host Info.plist and extension manifest matched the archive. Both current and old packages passed strict deep signature verification. No process executing the old bundle was observed.

Used Foundation FileManager.trashItem(at:resultingItemURL:) once, on only the exact old generated development application at its known DerivedData Debug path. The API returned its new Trash location and the original path was absent. The old source, ZIP rollback archive and new signed 0.1.5 bundle were retained. No Trash emptying, system database edits, forced PluginKit removal, preference/election change or consent automation. The returned Trash receipt is retained privately under build/qa-015-m61/old-app-trash-receipt.json.

Independent PluginKit observations now list exactly one extension registration, native 1.1.5. The new package's strict signature still passes. This resolves the duplicate *registered paths*, not all Safari runtime state.

An initial official state query after the removal returned unknown with SFErrorDomain 1 after four reads. Six further independent official state commands returned four enabled and two unknown; the two unknown invocations again exhausted four reads. The live Settings window still displayed two enabled XYZLCU rows and the old 0.1.0 detail. A normal background switch to General and back to Extensions succeeded; both actions preserved foreground application and pointer position, but the stale list/detail persisted. PluginKit remained at one registered path after this refresh. No additional removal or enablement action was attempted.

Conclusion: duplicate registration removal alone does not eliminate intermittent SafariServices state failure. Safari's currently running UI may retain stale data; a normal Safari quit and reopen is a reasonable next diagnostic, not an established fix. Do not quit Safari without the owner's approval while its App Store Connect draft and other tabs are open. Re-read exact extension detail and repeat official state checks after a normal restart, then request explicit permission for the owned loopback fixture if needed. Actual 0.1.5 identity/transport, session-storage recovery and hidden-tab readback remain unverified. Core/client RC7 unchanged. No XYZShare metadata or production page was edited. All observations and file operations were on M6-1.

Apple Foundation reference: https://developer.apple.com/documentation/foundation/filemanager/trashitem(at:resultingitemurl:)


## Post-restart settings verification (M6-1, 2026-12-09)

On reconnect, Safari was already running as PID 94915 (started 19:17:45 local time), replacing the prior PID 2684. Only a Start Page document window was initially observed; the old App Store Connect window ID was no longer available. No additional quit, forced restart, tab restoration, or production page edit was performed by this verification.

- PluginKit independently reported exactly one registration, native 1.1.5. Signed bundle verification and exact manifest/native versions 0.1.5/1.1.5 passed.
- Six read-only official state commands yielded five first-attempt authoritative disabled receipts and one unknown SFErrorDomain 1 after four attempts. No enabled receipt was observed. Raw structured observations are retained in the ignored build/qa-015-m61/status-after-safari-restart.json. The intermittent query error therefore remains; a successful state query does not mean the extension is enabled.
- The public settings-presentation command returned SETTINGS_OPEN_REQUEST_COMPLETED (delivery/presentation only). Subsequent actual AX readback of Settings > Extensions (window 856) showed one XYZLCU Web Engine Lab checkbox, value 0, and detail explicitly version 0.1.5. Unlike the pre-restart Settings observation, the old 0.1.0 duplicate row and detail were absent in this observation. The old package remains recoverable from Trash and the verified backup.
- The current extension must be explicitly enabled by the owner, followed by official enabled-state and native identity verification. If needed, the owner grants access only to the disposable owned loopback fixture and explicitly binds that document. Do not automate consent or widen scope. Actual 0.1.5 browser-session receipt recovery and hidden-tab acceptance have not yet run.

Conclusion: duplicate registered paths and the previously observed stale Settings display are resolved in the current observation. Extension enablement and one intermittent state-query failure remain open; RC7 AX multiline failure is not repaired. Core/client remain RC7, no new formal release and no XYZShare metadata modification or review submission.


## Live identity and session storage follow-up (M6-1, 2026-12-09)

The next read-only official status command reported enabled=true on the first attempt. The existing single PluginKit registration remained native 1.1.5. A new disposable owned loopback target loaded in Safari; the actual toolbar button was present. The extension initially requested local website permission. On the subsequent user-authorized visit the actual Lab popup was observable, without automating a consent grant. Its Read status output returned transactionJournal.available=true, count=0, recentReceipts=[], target=null. The browser-native identity challenge independently read back NATIVE_IDENTITY_MATCH, browser manifest 0.1.5 and native 1.1.5. These establish actual identity exchange and availability of session storage, not receipt persistence across a background reload.

One toolbar action reported contention, so its resulting state was inspected before any further action. No write was attempted. A later read-only diagnostic connection returned PORT_OBJECT_CREATED with deliveryVerified=false. A single new UUID native probe returned DELIVERY_OUTCOME_UNCERTAIN, exit 1. A separate Read status observation of that original UUID returned nativeConnected=true, transportProbe=null, target=null, and transactionJournal.available=true. The original UUID was not observed, so native-to-extension delivery is not accepted. No probe replay, no document binding or text mutation. The receipt journal remained empty. Local structured diagnostic evidence is retained in the ignored build directory.

The native host currently collapses dispatchMessage callback errors and its deadline into DELIVERY_OUTCOME_UNCERTAIN. A separately scoped diagnostic improvement should preserve the sanitized NSError domain/code and distinguish callback failure from deadline expiration while retaining the no-replay rule. The current observation cannot establish which of those occurred, nor a root cause. Actual write/readback and receipt recovery remain unverified. All operations were confined to M6-1 and the owned fixture; no production site or XYZShare metadata change, no new CLI or Lab release.
