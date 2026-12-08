# XYZLCU Safari Web Engine Lab 0.1.0

Independent, opt-in research integration. It does not replace XYZLCU 0.14.1 or the existing AX transaction engine. It is not a released or installed Safari extension, and it does not control App Store Connect.

## Scope and architecture

Safari containing application -> official SafariServices native dispatch -> authorized extension native port -> exact bound tab/window/document -> bounded local form edit -> independent value readback. The popup must explicitly bind the current owned lab document. A binding lasts at most five minutes; the native port, tab ID, window ID, full URL and a document-specific random token are rechecked. Navigation, removal, revocation or disconnect invalidates the route. A document session admits at most 128 unique request IDs, with no automatic replay or persistence. Unknown results are not success.

The manifest requests only nativeMessaging and loopback host access. The content protocol further limits the full URL to the exact /xyzlcu-lab/<32 hex>/index.html route, with the owned-page marker. It refuses nonlab origins, file/password inputs, hidden/read-only/disabled elements, duplicate IDs, stale expected values, mismatched identities and unsupported operations. It only replaces text in existing textarea or text inputs. Ordinary untrusted DOM input/change notifications are used to notify the owned test page. No trusted event emulation, automatic permission grant, browser focus, arbitrary script command, file attachment, form submit, browser session access, cookie access or private API. The test does not establish support for third-party websites.

## Reproduce the completed tests

From the repository root, on macOS with Xcode and Node.js:

```sh
python3 Integrations/SafariWebEngine/Tests/run-webkit-fixture.py
node Integrations/SafariWebEngine/Tests/background-routing.test.cjs
Integrations/SafariWebEngine/build-lab.sh "$PWD/build/safari-web-lab-new"
```

The destination must be new. The build uses Apple's Safari Web Extension Packager, a narrowly scoped fix for Xcode 27.2's generated host bundle identifier, explicit Swift 6 mode, macOS 13 deployment target and unsigned arm64 compilation. No signing settings or production apps are changed. The generated build remains under ignored build/. An actual signed and enabled Safari test requires a separate developer signing and explicit user permission step.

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

Only synthetic content may be passed on the command line; process arguments are not a production secret transport. The native callback reports delivery attempt only (verified:false), not application success. Read the same request UUID in the extension popup and independently inspect the owned fixture value. If receipt is missing, expired, changed, or uncertain, do not replay. A live Safari port envelope, delivery, actual tab mutation, foreground/pointer behavior, lifecycle, signing and permission workflow all remain unverified. The current lab must not be used for third-party sites, store metadata or file uploads.

## Current evidence

See [actual validation](../../docs/validation/SAFARI_WEB_ENGINE_LAB.md). The hidden real WebKit fixture passed 18/18 checks, the mocked background routing suite passed 14/14, and the unsigned Xcode host/extension build succeeded. Resource hashes and identifiers were checked. These distinct checks do not constitute live Safari extension acceptance.
