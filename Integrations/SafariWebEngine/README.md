# XYZLCU Safari Web Engine Lab 0.1.10 unified candidate

Current integrated 0.1.10/native 1.1.10 combines RC8 UI, M4 IndexedDB journal/binding/native contract/optional mirror and M6-1 monotonic delivery policy. Native callback includes original stage and UUID fields plus sanitized phase/timing diagnostics; callback is not DOM proof. Default nativeMessaging and loopback scope unchanged. Unsigned build and 74 UI checks passed; no real 0.1.10 Safari acceptance. [Unified validation](../../docs/validation/UNIFIED_RC9_20261209.md).

Independent opt-in research integration. This does not replace the installed XYZLCU core or extend website permissions. Core RC7 is a separate published pre-release and both AX multiline routes still fail the owned WebKit acceptance. Lab 0.1.4/native 1.1.4 has a verified Apple Development build and local signed archive on M6-2. The actual state query returned enabled four times, and one read-only native dispatch returned DELIVERY_CALLBACK_ONLY. Subsequent authorized live acceptance verified browser nonce receipt, actual background-app multiline replacement and separate readback on a selected visible owned loopback tab. A subsequent real hidden-tab mutation and visible-decoy isolation passed independent page evidence, but reopening the popup returned no native connection, target or receipt. Full hidden-tab receipt/readback and production-site acceptance remain outstanding. It does not control App Store Connect. [0.1.4 evidence and remaining acceptance](../../docs/validation/SAFARI_WEB_ENGINE_0.1.4_20261209.md).

## Diagnostic port before any webpage binding

On M6-2, the signed enabled 0.1.4 extension's actual toolbar press on a disposable local page displayed Safari's website-access consent prompt for 127.0.0.1. Enabled state is not site authorization. If the native permission prompt is shown instead of the Lab popup, the owner must decide whether to grant local access (prefer the temporary one-day option for this test). Do not automate the grant or extend it to other sites. After the owner granted one-day local access, real popup nonce and selected-tab text acceptance passed. This is not a grant to third-party sites.

In the already enabled Lab popup, choose **Connect diagnostic port**. This performs a native identity query and creates a port object, without authorizing a webpage. Run the corresponding signed containing executable with a newly generated UUID:

\`\`\`sh
PROBE_ID="$(uuidgen)"
echo "$PROBE_ID"
"/path/to/XYZLCUWebLab.app/Contents/MacOS/XYZLCUWebLab" --xyzlcu-lab-probe "$PROBE_ID"
\`\`\`

The native callback is delivery-only. Use **Read status** in the popup; transportProbe must report NATIVE_PORT_PROBE_RECEIVED, the same UUID and manifestVersion equal to the exact running signed Lab version (0.1.10 for the new candidate). This is a read-only transport test, not text acceptance. Missing or uncertain evidence must not cause automatic replay or permission changes. After successful transport proof use the original explicit owned-loopback binding and separate readback acceptance below. Reject CR line endings and LF in a single-line input before mutation; for textarea exact LF writes, synchronous DOM replacement/rollback before change notification produces uncertainty.

## Scope and architecture

Safari containing application -> official SafariServices native dispatch -> authorized extension native port -> exact bound tab/window/document -> bounded local form edit -> independent value readback. The popup must explicitly bind the current owned lab document. Before binding, a read-only native identity challenge checks a fresh request UUID, the browser manifest version, extension bundle identifier and expected native marketing/build versions. The Check native version button runs this challenge without binding a tab. A mismatched or unavailable native identity refuses binding; it does not alter permissions. A binding lasts at most five minutes; the native port, tab ID, window ID, full URL and a document-specific random token are rechecked. Navigation, removal, revocation or disconnect invalidates the route. A document session admits at most 128 unique request IDs, with no automatic replay or persistence. Unknown results are not success.

The manifest requests only nativeMessaging and loopback host access. The content protocol further limits the full URL to the exact /xyzlcu-lab/<32 hex>/index.html route, with the owned-page marker. It refuses nonlab origins, file/password inputs, hidden/read-only/disabled elements, duplicate IDs, stale expected values, mismatched identities and unsupported operations. It only replaces or compares text in existing textarea or text inputs. The read-only verifyText operation returns an exact equality receipt without returning field contents, emitting events or changing focus. Replacement uses one dispatch with bounded post-write observation delays of 0, 40 and 120 ms; a delayed reversion or replaced node reports uncertainty, not success. The observation window does not prove remote persistence. Ordinary untrusted DOM input/change notifications are used to notify the owned test page. No trusted event emulation, automatic permission grant, browser focus, arbitrary script command, file attachment, form submit, browser session access, cookie access or private API. The test does not establish support for third-party websites.

## Reproduce the completed tests

From the repository root, on macOS with Xcode and Node.js:

```sh
python3 Integrations/SafariWebEngine/Tests/run-webkit-fixture.py
node Integrations/SafariWebEngine/Tests/background-routing.test.cjs
Integrations/SafariWebEngine/build-lab.sh "$PWD/build/safari-web-lab-new"
```

The destination must be new. The build uses Apple's Safari Web Extension Packager, a narrowly scoped fix for Xcode 27.2's generated host bundle identifier, explicit Swift 6 mode, macOS 13 deployment target and unsigned arm64 compilation. No signing settings or production apps are changed. The generated build remains under ignored build/. A signed local development build can be generated with the optional --sign-team argument using an existing local Apple Development identity. Safari enablement and website access still require an explicit user permission step.

## Manual acceptance after a legitimately signed lab build

1. Verify host ID com.xyztech.xyzlcu.weblab and extension ID com.xyztech.xyzlcu.weblab.Extension. Sign only the isolated lab using the normal Apple development workflow; do not change the existing XYZLCU installation or any production application. Launch the containing app and explicitly enable the lab extension in Safari Settings. Grant access only to the owned loopback fixture. Do not automate consent or disable platform protection.
2. Start a disposable loopback fixture in a terminal you control:

```sh
python3 Integrations/SafariWebEngine/Tests/run-webkit-fixture.py --serve-only
```

3. Open the emitted exact URL in Safari. Click the lab extension popup, then Bind this lab tab. Save the displayed target JSON (not the wrapper) to a local test file named target.json. Make another app frontmost. Binding is an explicit, temporary authorization, not a general control grant.
4. The containing app's executable accepts a single base64-encoded synthetic JSON request after --xyzlcu-lab-command. Use the exact target object and a fresh request UUID. Example invocation for a locally signed lab build, with a synthetic fixture only:

```sh
python3 - "/absolute/path/to/signed/XYZLCUWebLab.app" target.json <<'PY'
import base64, json, pathlib, subprocess, sys, uuid
app = pathlib.Path(sys.argv[1])
target = json.loads(pathlib.Path(sys.argv[2]).read_text())
request = {
    "version": 1,
    "requestId": str(uuid.uuid4()),
    "operation": "replaceText",
    "target": target,
    "fieldId": "notes",
    "expected": "Initial fixture note",
    "value": "Line one\nLine two\nLine three",
}
payload = base64.b64encode(json.dumps(request).encode()).decode()
print("requestId:", request["requestId"], flush=True)
subprocess.run([str(app / "Contents/MacOS/XYZLCUWebLab"),
                "--xyzlcu-lab-command", payload], check=True)
PY
```

For an independent comparison after inspecting the replacement receipt, construct a new request with a fresh UUID, `operation: "verifyText"`, the same bound target and field ID, and `expected` equal to the intended synthetic text. Omit `value` entirely. Send it as a distinct command, then inspect its exact request UUID in the popup. The owned page now also renders a visible DOM report of the notes value, event counters and visibility, separate from the extension's receipt. Compare that report with the expected text. A matching DOM receipt still does not imply a remote form submission or persistence.

Only synthetic content may be passed on the command line; process arguments are not a production secret transport. The native callback reports delivery attempt only (verified:false), not application success. Read the same request UUID in the extension popup and independently inspect the owned fixture value. If receipt is missing, expired, changed, or uncertain, do not replay. The later 0.1.4 live selected-tab acceptance verified these steps within its authorized owned-loopback scope; inactive-tab coverage and production compatibility remain outstanding. The current lab must not be used for third-party sites, store metadata or file uploads.

## Inactive-tab acceptance with two owned documents

The selected-visible-tab live acceptance is not evidence for an inactive tab. Start the reusable fixture in a new private output directory:

    python3 -B Integrations/SafariWebEngine/Tests/live-pair-fixture.py --selftest
    python3 -B Integrations/SafariWebEngine/Tests/live-pair-fixture.py --serve /tmp/xyzlcu-pair-NEW

Use a different unused directory for each run. The server prints the two exact local URLs and synthetic expected text, writes fixture.json, and stops after 480 seconds (or Ctrl-C / a stop marker in its output directory). It never authorizes or writes a browser document.

Open the target URL, complete the native probe and explicit target binding, and record its target JSON. Dismiss the extension popup normally, then click the target page's **Open decoy tab** link. If Safari opens it without selecting it, select the new owned decoy tab manually. Keep the original target tab intact; do not reload it. Make another app foreground. The following read-only check must pass before dispatch:

    python3 -B Integrations/SafariWebEngine/Tests/live-pair-fixture.py --check-before /tmp/xyzlcu-pair-NEW

The exact target must be hidden, the decoy visible, both initial values unchanged, and both documents' event counts zero. Use the existing replaceText protocol once, with fieldId notes, expected equal to fixture.json's target initial value and value equal to its expected synthetic multiline text. Use the original binding, a new request ID and the existing native identity/expiry guards. Do not retry an uncertain action. Inspect the exact write receipt through Read status without rebinding the decoy. Use a distinct verifyText request with a fresh UUID. Then run:

    python3 -B Integrations/SafariWebEngine/Tests/live-pair-fixture.py --check-after /tmp/xyzlcu-pair-NEW

Require both matching native receipts, unchanged foreground application, and independent page evidence of exact hidden-target text with one input/change event each; the decoy must remain unchanged. If the before gate fails, do not dispatch. A passed synthetic selftest is not a passed live Safari test. Revoke the binding and stop the fixture at the end.

## Current evidence

See [actual validation](../../docs/validation/SAFARI_WEB_ENGINE_LAB.md). The 0.1.1 hidden real WebKit fixture passed 27/27 checks and the mocked routing suite passed 16/16. On 0.1.3 the same hidden WebKit suite passed 27/27, routing passed 21/21, the new Swift state policy tests passed 8/8 and an Apple Development build succeeded. The 0.1.4 signed build, browser identity/nonce, explicit binding and live selected-visible-tab write/readback were subsequently verified on M6-2. The committed two-document setup gate and post-mutation page evidence subsequently passed in real Safari. The popup receipt and separate verifyText did not pass because the original binding was no longer observable; do not repeat the write. The earlier 0.1.0 results are historical. Resource hashes and identifiers were checked. These distinct checks do not constitute live Safari extension acceptance.

## Local M4 receipt lifecycle candidate 0.1.6

An extension-origin IndexedDB journal records up to 32 prepared/completed operations using UUID, operation, context, timestamps and exact receipt metadata only. It does not store page text, URL, tab/window/field IDs, document token or a replayable command. It never recovers authority. Pending records cannot be evicted; at capacity the oldest completed record may be evicted, or admission is refused if all are pending. Missing or corrupt database reads are not treated as successful empty history. Caller-side 3/5/15-second budgets do not cancel an already issued browser action.

Read status includes the live binding/port, active request, context UUID and separate journal history. An earlier prepared record with no active operation is outcome-uncertain. A recovered completed receipt must be matched to the original UUID and independent page evidence; it is not evidence of current authorization or website persistence. If the journal cannot be prepared, no content command is sent. No replay after an uncertain result or late receipt.

Run on owned fixtures:

    node Integrations/SafariWebEngine/Tests/background-routing.test.cjs
    node Integrations/SafariWebEngine/Tests/receipt-journal.test.cjs
    python3 Integrations/SafariWebEngine/Tests/run-receipt-journal-fixture.py

The local M4 development candidate passed 40/40 routing, 9/9 journal policy, 15/15 actual disposable WebKit database/reload, 32/32 prior DOM checks and 72/72 packaged interface checks. Unsigned arm64 build and exact resource comparison passed; manifest permissions are unchanged. Actual signed Safari extension-origin persistence is not yet verified. Continue the manual acceptance on a new owned fixture, never replay the earlier hidden-tab request. [Evidence](../../docs/validation/SAFARI_WEB_ENGINE_0.1.6_M4_RECEIPTS_20261209.md).

## Local M4 binding lifecycle candidate 0.1.7

Explicit binding now has an eight-second monotonic overall budget; each async boundary and the final route publication must remain within it. A timeout does not cancel a message already delivered to content, and cannot create a local route. Local revocation is immediate; a three-second observation distinguishes exact-token document acknowledgement from unconfirmed remote state. Late revocation of an old token cannot revoke a newer binding. No permission expansion or automatic replay.

Run `node Integrations/SafariWebEngine/Tests/binding-lifecycle.test.cjs`. The pre-fix stall was reproduced, and all nine new checks plus the original routing/journal, actual WebKit and packaged UI suites passed. New Lab remains unsigned and uninstalled. [Evidence](../../docs/validation/SAFARI_WEB_ENGINE_0.1.7_M4_BINDING_20261209.md).

M4 0.1.7 follow-up: existing Apple Development signed build registered successfully after correcting a certificate display-name/team-ID mismatch; official Safari readback verified enabled=true after explicit user action. No valid live document binding receipt or mutation verified. The actual named background Safari toolbar capability sample lacked AXPress; do not attempt another route after refusal. See [M4 live diagnostic](../../docs/validation/M4_AX_PRESS_CAPABILITY_20261209.md).

## Local M4 native request contract candidate 0.1.8

Use `--xyzlcu-lab-validate BASE64` with a synthetic fixture request to check the native schema without querying Safari or dispatching a message. The normalized validated request is used by the existing explicit command path. Correlated native receipts report discovery/transport stage only; `verified` and `bindingVerified` remain false. A browser receipt and independent page evidence are separate. Existing loopback scope and permissions remain unchanged.

Cross-runtime test: `python3 Integrations/SafariWebEngine/Tests/native-request-contract-checks.py`. Actual unsigned isolated build and 224 aggregate checks passed. Not installed or tested on live Safari. [Evidence](../../docs/validation/SAFARI_WEB_ENGINE_0.1.8_M4_NATIVE_CONTRACT_20261209.md).

## Optional native historical receipt mirror (0.1.9)

Default builds do not carry a receipt-group configuration. The containing executable's `--xyzlcu-lab-receipt UUID` performs a historical read without sending a message; an unconfigured build reports RECEIPT_MIRROR_DISABLED. Only a committed terminal browser-journal row can be mirrored, using a separately opted-in native group. Mirror storage or acknowledgement cannot authorize or repeat any page action.

Use `python3 Integrations/SafariWebEngine/Tests/native-receipt-mirror-checks.py` and `python3 -B Integrations/SafariWebEngine/Tests/receipt-mirror-config-checks.py`. After separate capability approval, prepare a fresh signed development build using `--sign-team TEAMID --receipt-mirror`, verify both group entitlements and run the explicitly authorized owned fixture. The default unsigned and fixture evidence is recorded [here](../../docs/validation/SAFARI_WEB_ENGINE_0.1.9_M4_RECEIPT_MIRROR_20261209.md). An explicit signed M4 0.1.9 build subsequently passed both target signatures and group-entitlement checks; actual signed host lookup returned RECEIPT_NOT_FOUND. Two versions are registered and identifier-only official state recovered from unknown to enabled. This does not identify the active browser version or demonstrate extension receipt publication. Fresh identity and owned-document binding are still required. [Signed evidence](../../docs/validation/SAFARI_WEB_ENGINE_0.1.9_M4_SIGNED_MIRROR_20261209.md).

## Signed development build and state checks

Build with an existing local development identity only, without provisioning updates:

```sh
Integrations/SafariWebEngine/build-lab.sh "$PWD/build/safari-web-lab-signed-new" --sign-team YOURTEAMID
```

Replace YOURTEAMID with the actual ten-character developer team ID. Use a new output directory. The script does not register App IDs, install, enable or grant website access. The manifest drives native development versions through lab-version.py; native major is manifest major + 1 to exceed the historical 1.0 template version. Both native bundles must match the calculated marketing and build versions, and the packaged manifest must match source. Xcode may register its newly built development extension with macOS. Both targets retain sandbox and Hardened Runtime. The test application requests neither user-selected file access nor native network privileges; the extension manifest remains loopback-only.

Read only the registered extension state from its containing executable:

```sh
"/path/to/XYZLCUWebLab.app/Contents/MacOS/XYZLCUWebLab" --xyzlcu-lab-status
```

A successful state readback has code EXTENSION_STATE, stateReadback:true and enabled:true or false. stateAttempts reports the actual discovery reads (at most four). Only SFErrorDomain code 1 admits three bounded read-only retries, after 150, 300 and 600 ms. Disabled state or another error terminates immediately. Native delivery is never replayed. It includes hostMarketingVersion and hostBuildVersion. On an API error, the status remains unknown and includes the NSError domain and numeric code, not localized descriptions or account data. verified:false deliberately means no webpage mutation is proven. If disabled, the user must enable the lab extension in Safari Settings > Extensions. No automated activation. After that, grant access only to the disposable loopback page and bind it in the popup before testing native delivery.

On M6 the signed lab is registered, and disabled-state regression passed (three real state queries, invalid arguments, malformed request, disabled command guard and bundle checks). The first state query exited without a receipt; the explicit command entry point then exposed a Swift 6 runtime executor assertion in SafariServices' callback. The official async state API fixed the observed crash. No actor-check relaxation. See the signed-state validation section for the remaining live acceptance boundary.

## One-time explicit Safari settings presentation

The signed containing application supports `--xyzlcu-lab-open-settings` to request Apple's public async extension-preferences presentation API. It takes no extra arguments, does not enable the extension, does not grant any website access and does not change other Safari settings. This command may present UI and is for initial setup only, never the background editing route.

The successful receipt is SETTINGS_OPEN_REQUEST_COMPLETED with verified:false. This reports the API callback, not an enabled extension or even a visible window; inspect the actual settings or query --xyzlcu-lab-status separately. On M6 the actual Safari Extensions settings window and the exact XYZLCU Web Engine Lab entry were read back, and the extension remained disabled. User must select the checkbox. No automated consent or browser scope expansion. Invalid settings arguments were rejected before presentation.

## Approved brand icon checkpoint

The signed M6 lab uses the approved glass-window X artwork in its native AppIcon, host page, and Safari manifest icons. The actual Safari Extensions list and details show it; the user-authorized enabled state was preserved. Shared source resources are documented in [Assets/Brand](../../Assets/Brand/README.md). The current source contains the verified 64px PNG and its native small-size derivatives, not the full master. To import the exact full-resolution archive when available on the development Mac:

```sh
python3 Integrations/SafariWebEngine/import-full-brand-assets.py /absolute/path/XYZLCU-IconAssets.zip
python3 Integrations/SafariWebEngine/import-full-brand-assets.py /absolute/path/XYZLCU-IconAssets.zip --apply
```

The first command validates the exact archive and all dimensions, paths and hashes without writing. The second requires a clean working tree and preserves backups. It changes source resources only. Build a new verified lab using build-lab.sh, or refresh the existing generated Xcode project's icon resource references before a signed in-place rebuild. Verify actual Safari enabled state and icon display after rebuilding. No additional browser permissions, stable CLI upgrade or full-resolution build is implied by this import command.
