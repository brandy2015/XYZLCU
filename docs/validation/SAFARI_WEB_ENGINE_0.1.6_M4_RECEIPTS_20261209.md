# Safari Lab 0.1.6 — M4 receipt lifecycle development evidence

Date: 2026-12-09. Local branch: `codex/m4-ax-verification-20261209`. Baseline: `2c035fa061707a7446925bdf00e5a1e2508c6190` (unpublished core RC8 source + scoped AX verification patch, independent Lab 0.1.5). The installed Client/Core on M4 remain 0.14.2-rc.7. Main, the published tags and the core deployment baseline are unchanged. Lab manifest 0.1.6 derives native version 1.1.6.

## Scope and observed failure

The previously authorized 0.1.4 hidden-target Safari test recorded an exact synthetic multiline value, one input/change event each and an unchanged decoy in independent page evidence. The popup subsequently had no native port, binding or receipt. No independent verification request was sent. This was a failed end-to-end receipt gate, not an invitation to replay. See [original hidden-tab evidence](SAFARI_WEB_ENGINE_0.1.4_HIDDEN_EVIDENCE_20261209.json).

Apple documents nonpersistent MV3 background pages. A background context reload is consistent with, but not proven to have caused, the prior receipt loss. References:
- https://developer.apple.com/documentation/safariservices/assessing-your-safari-web-extension-s-browser-compatibility
- https://developer.apple.com/documentation/safariservices/optimizing-your-web-extension-for-safari

The Lab remains restricted to explicitly authorized owned loopback fixtures. It does not fix native AX multiline writes, control WordPress or production sites, grant authorization, create trusted user events, or submit forms.

## Changes

- Add a separate extension-origin IndexedDB metadata journal with a bounded 32-record store, exact schema and atomic prepare/complete transitions. Record only schema, context UUID, request UUID, operation, timestamps and validated receipt. Never store URL, tab/window ID, field ID, document token, old/new value or a replayable request. Retain pending records; only the oldest completed record can be evicted at capacity. A full pending store refuses admission. Corrupt/unsupported storage is not interpreted as an empty history.
- Commit the prepared record before the sole content dispatch, then re-read the exact current tab and bound target. Retained UUIDs are refused. Only the original context can complete its prepared record; a terminal record cannot be overwritten. The journal is not an authorization source or an automatic recovery queue. Retention does not establish an unlimited global replay ledger.
- Validate the exact receipt schema, UUID, operation and coherent result flags rather than UUID alone. Separate in-flight status and historical receipts from the live port and binding. A new context cannot recover authorization from metadata. A historical prepared record is outcome-uncertain, not proof of either dispatch or non-dispatch.
- Bound tab reads to 5 seconds, content delivery observation to 15 seconds and each IndexedDB operation to 3 seconds. These are caller-side deadlines, not cancellation of a browser action or proof of durable storage. On an uncertain attempted replacement or journal completion failure, invalidate the corresponding in-memory route. Late replies do not upgrade the recorded uncertainty or cause replay. A failed prepare refuses before content dispatch.
- Expose current context UUID, active request metadata and journal availability/history in Read status. Distinguish in-flight, historical, uncertain and unavailable state in the popup, preserving full JSON.
- No new manifest permissions, host scope, native entitlement, content-script admission, input fallback, signing identity or production-site integration. No forced background persistence. IndexedDB is experimental in the extension-origin environment; do not claim it works in all Safari profiles or survives process/browser shutdown until actual live acceptance.

## Actual M4 validation

Environment: macOS 27.2.1 (26B131), Xcode 27.2 (27B52), Swift compiler 6.4.2, arm64; Node v24.10.0.

| Check | Actual result |
| --- | --- |
| Background routing mock | 40/40 (31 existing + 9 new) |
| Journal transition / capacity policy mock | 9/9 |
| Real IndexedDB in disposable WKWebView, including reload | 15/15 |
| Existing real owned WebKit text fixture | 32/32 |
| Two-document evidence generator selftest | PASS, synthetic only |
| Isolated unsigned Swift 6 arm64 Debug Lab build | BUILD SUCCEEDED; manifest 0.1.6 / native 1.1.6 verified |
| Packaged scripts/resources and manifest comparison | Exact bytes; manifest differs only in version and added journal script |
| Actual packaged WebKit host/popup UI | 72/72; no live Safari permission inferred |

The IndexedDB fixture used a fresh loopback origin and a disposable nonpersistent WKWebView data store; it exercised actual serialized database transactions and a new document JS context with the same store. Exactly one concurrent preparation of one UUID succeeded; completed metadata and a prepared uncertain record survived the document reload. No raw request fields were retained; wrong-context completion and terminal rewrites were refused. It did not use Safari's registered extension origin or prove extension event-page shutdown/restart persistence.

No native AX multiline acceptance was rerun because the core code is unchanged from the preceding M4 patch. Both prior independent AX WebKit gates remain failed (zero DOM input events). No signed Lab installation, extension enablement, website grant, live hidden Safari write, published release, or production policy edit occurred.

## Reproduction

```sh
L=Integrations/SafariWebEngine
node "$L/Tests/background-routing.test.cjs"
node "$L/Tests/receipt-journal.test.cjs"
python3 "$L/Tests/run-receipt-journal-fixture.py"
python3 "$L/Tests/run-webkit-fixture.py"
python3 -B "$L/Tests/live-pair-fixture.py" --selftest
"$L/build-lab.sh" "$PWD/build/lab-0.1.6-new"
```

The UI runner uses the packaged host and popup with the unchanged original test controls, plus four added cases per popup. See the UI build/reproduction commands in [UI_REFRESH_20261209.md](UI_REFRESH_20261209.md).

Local ignored evidence: `build/m4-safari-lab-routing-0.1.6.log`, `build/m4-safari-lab-journal-policy-0.1.6.log`, `build/m4-safari-journal-webkit-20261209.log`, `build/m4-safari-lab-webkit-0.1.6.log`, `build/m4-safari-lab-pair-selftest-0.1.6.log`, `build/m4-safari-lab-build-0.1.6.log`, `build/m4-safari-lab-ui-0.1.6.log`. Built Lab at `build/safari-lab-0.1.6-m4-20261209/DerivedData/Build/Products/Debug/XYZLCUWebLab.app`, UI report at `build/safari-lab-0.1.6-m4-ui-20261209/screens/report.json`. These are local development artifacts, not publication assets.

## Remaining acceptance

Use the existing explicit, signed, user-authorized loopback-only setup and independent two-document page evidence on a new fixture. Observe current context UUID and journal availability before dispatch. For a completed request, compare the exact UUID in the journal, not a different live receipt. If the context changed, no live binding is implied. If a prepared record remains or the journal is unavailable, inspect independent page state and never replay. A distinct verifyText operation needs a still-valid explicitly authorized target and a fresh UUID; do not restore a lost binding or infer authority from stored metadata. Require actual Safari extension-origin persistence across event-page lifecycle, the original receipt and separate readback before closing hidden-tab acceptance. The prior WordPress blocker remains open.
