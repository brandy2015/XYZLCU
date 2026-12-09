# XYZLCU Safari Web Engine Lab 0.1.5

Independent opt-in research integration. Lab 0.1.5/native 1.1.5 adds a bounded browser-session receipt journal and explicit nonpersistent background lifecycle. On M6-1 mocked routing 44/44, hidden WebKit 32/32, state policy 8/8 and signed development build passed; actual Safari state was enabled in 2/4 queries, unknown in 2/4. A later normal Foundation Trash operation removed only the obsolete 0.1.0 development app; PluginKit now reports one registration. Running Safari Settings still shows stale rows, and six post-cleanup official state reads returned four enabled and two unknown. A later reconnect found Safari already restarted. PluginKit and Settings now each showed one Lab 0.1.5 entry, with its checkbox unchecked; five of six official state reads confirmed disabled, one was unknown. A subsequent authorized live observation confirmed enabled state, exact browser-native identity and session-storage availability. The diagnostic native port was created, but its single native UUID probe returned uncertain delivery and no matching browser receipt. Actual native-to-browser delivery and receipt persistence remain unverified. Live 0.1.5 storage/hidden-tab acceptance remains outstanding. Core RC7 is separate and still fails both AX multiline routes. Lab 0.1.4's real selected-visible-tab write/readback and hidden-tab page-only mutation are historical evidence, not 0.1.5 acceptance. No App Store Connect control or production website access. [0.1.5 evidence](../../docs/validation/SAFARI_WEB_ENGINE_0.1.5_M61_20261209.md).

## Diagnostic port before any webpage binding

On M6-2, the signed enabled 0.1.4 extension's actual toolbar press on a disposable local page displayed Safari's website-access consent prompt for 127.0.0.1. Enabled state is not site authorization. If the native permission prompt is shown instead of the Lab popup, the owner must decide whether to grant local access (prefer the temporary one-day option for this test). Do not automate the grant or extend it to other sites. After the owner granted one-day local access, real popup nonce and selected-tab text acceptance passed. This is not a grant to third-party sites.

In the already enabled Lab popup, choose **Connect diagnostic port**. This performs a native identity query and creates a port object, without authorizing a webpage. Run the corresponding signed containing executable with a newly generated UUID:

\`\`\`sh
PROBE_ID="$(uuidgen)"
echo "$PROBE_ID"
"/path/to/XYZLCUWebLab.app/Contents/MacOS/XYZLCUWebLab" --xyzlcu-lab-probe "$PROBE_ID"
\`\`\`

The native callback is delivery-only. Use **Read status** in the popup; transportProbe must report NATIVE_PORT_PROBE_RECEIVED, the same UUID and manifestVersion 0.1.4. This is a read-only transport test, not text acceptance. Missing or uncertain evidence must not cause automatic replay or permission changes. After successful transport proof use the original explicit owned-loopback binding and separate readback acceptance below. Reject CR line endings and LF in a single-line input before mutation; for textarea exact LF writes, synchronous DOM replacement/rollback before change notification produces uncertainty.

## Scope and architecture

Safari containing application -> official SafariServices native dispatch -> authorized extension native port -> exact bound tab/window/document -> bounded local form edit -> independent value readback. The popup must explicitly bind the current owned lab document. Before binding, a read-only native identity challenge checks a fresh request UUID, the browser manifest version, extension bundle identifier and expected native marketing/build versions. The Check native version button runs this challenge without binding a tab. A mismatched or unavailable native identity refuses binding; it does not alter permissions. A binding lasts at most five minutes; the native port, tab ID, window ID, full URL and a document-specific random token are rechecked. Navigation, removal, revocation or disconnect invalidates the route. A document session admits at most 128 unique request IDs, with no automatic replay or persisted authority. Lab 0.1.5 also records bounded receipt metadata in browser.storage.session, with a ten-minute lifetime; no binding restoration. Unknown results are not success.

The manifest requests only nativeMessaging, storage and unchanged loopback host access. The receipt path requires Safari 16.4+ session storage; unavailable storage refuses dispatch rather than falling back to disk or an unjournaled write. The content protocol further limits the full URL to the exact /xyzlcu-lab/<32 hex>/index.html route, with the owned-page marker. It refuses nonlab origins, file/password inputs, hidden/read-only/disabled elements, duplicate IDs, stale expected values, mismatched identities and unsupported operations. It only replaces or compares text in existing textarea or text inputs. The read-only verifyText operation returns an exact equality receipt without returning field contents, emitting events or changing focus. Replacement uses one dispatch with bounded post-write observation delays of 0, 40 and 120 ms; a delayed reversion or replaced node reports uncertainty, not success. The observation window does not prove remote persistence. Ordinary untrusted DOM input/change notifications are used to notify the owned test page. No trusted event emulation, automatic permission grant, browser focus, arbitrary script command, file attachment, form submit, browser session access, cookie access or private API. The test does not establish support for third-party websites.

## Native delivery diagnostics (0.1.5 host revision)

Native probe and text commands now share the Swift 6 MainActor delivery policy. Existing code and exit status remain compatible; diagnosticSchema 1 adds phase, requestId, operation, dispatchAttempted, stateAttempts/stateEnabled when available, monotonic elapsedMs/dispatchElapsedMs and sanitized optional system errorDomain/errorCode. stateDisabled/stateUnavailable/stateDeadline are pre-dispatch; callbackSuccess/callbackError/deliveryDeadline apply after admission. An uncertain result is never replayed. Even callbackSuccess only describes the provider callback, not the browser receipt. Run the new policy suite independently:

    swiftc -swift-version 6 -parse-as-library Integrations/SafariWebEngine/Native/SafariStateReadPolicy.swift Integrations/SafariWebEngine/Native/SafariDeliveryPolicy.swift Integrations/SafariWebEngine/Tests/SafariDeliveryPolicyTests.swift -o /tmp/xyzlcu-delivery-tests
    /tmp/xyzlcu-delivery-tests

Actual M6-1 signed host revision passed 20/20 delivery policy, 8/8 state policy, 44/44 routing and 32/32 hidden WebKit. All 15 extension files remained byte-identical. Xcode nevertheless changed the registration UUID and official state returned disabled; the new real probe accurately reported stateDisabled without dispatch. Re-enable only through normal owner authorization, then use a fresh diagnostic UUID. Do not replay the earlier uncertain probe. [Evidence](../../docs/validation/SAFARI_WEB_ENGINE_0.1.5_M61_20261209.md).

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

## Session receipt recovery (0.1.5)

After a background-context reload, use Read status and inspect transactionJournal.recentReceipts for the exact request UUID. A completed record is historical evidence only; prepared records are uncertain. Session storage is bounded to 128 entries and ten minutes from admission, with eight recent entries displayed. The browser session may end or storage may be unavailable; neither absence nor expiration permits replay. Explicit new binding and a fresh verifyText request provide a separate read-only comparison, without restoring the original authorization. No raw content or target identity is stored. The mocked reload tests passed; actual Safari session storage and hidden-tab receipt recovery must still be verified.

## Current evidence

See [actual validation](../../docs/validation/SAFARI_WEB_ENGINE_LAB.md). The 0.1.1 hidden real WebKit fixture passed 27/27 checks and the mocked routing suite passed 16/16. On 0.1.3 the same hidden WebKit suite passed 27/27, routing passed 21/21, the new Swift state policy tests passed 8/8 and an Apple Development build succeeded. The 0.1.4 signed build, browser identity/nonce, explicit binding and live selected-visible-tab write/readback were subsequently verified on M6-2. The committed two-document setup gate and post-mutation page evidence subsequently passed in real Safari. The popup receipt and separate verifyText did not pass because the original binding was no longer observable; do not repeat the write. The earlier 0.1.0 results are historical. Resource hashes and identifiers were checked. These distinct checks do not constitute live Safari extension acceptance.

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
