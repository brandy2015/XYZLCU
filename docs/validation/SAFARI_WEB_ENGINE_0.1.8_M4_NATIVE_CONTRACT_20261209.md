# Safari Lab 0.1.8 — native request contract on M4

Date: 2026-12-09. Branch: `codex/m4-ax-verification-20261209`. Base: `eb7a866b4f10b15317b56a32158ec7adabfa97ff`. Manifest 0.1.8; native host 1.1.8. This is an unpublished, isolated development build, not the registered 0.1.7 Lab or installed core RC7.

## Native transport boundary

Apple documents app-to-extension messaging through SFSafariApplication.dispatchMessage and a browser-native port, as well as nonpersistent background lifecycles. The native callback is not DOM evidence. References:
- https://developer.apple.com/documentation/safariservices/messaging-between-the-app-and-javascript-in-a-safari-web-extension
- https://developer.apple.com/documentation/safariservices/optimizing-your-web-extension-for-safari

The new native request parser validates exact request/target key sets, numeric types and safe integer bounds, canonical loopback fixture URL, ASCII UUID and field identifiers, well-formed Unicode and UTF-16 length. The existing 24,000-byte native transport limit remains independent of the 4,000 UTF-16-unit text limit; JSON escape expansion can exceed the transport bound even for otherwise valid text. Serialize the actually validated object before dispatch to avoid inconsistent parsing of duplicate JSON members. No production origin, new permission, click, file input or general selector is added.

The read-only `--xyzlcu-lab-validate BASE64` command returns REQUEST_VALIDATED with request UUID, operation and stage, dispatchAttempted=false, callbackReceived=false, bindingVerified=false, verified=false and automaticRetry=false. It performs no Safari state query or dispatch. For the existing command path, typed outcomes distinguish extension discovery failure or timeout before dispatch, native callback only, callback error and delivery timeout. No callback proves browser binding or webpage success. This is an additive native transport receipt, not a replacement for the independent browser receipt journal. No automatic replay or recovery of authorization.

## Actual validation

| Check | Result |
| --- | --- |
| Swift/JavaScript synthetic request contract | 43/43 |
| Background routing mock | 40/40 |
| Binding lifecycle mock | 9/9 |
| Receipt journal policy mock | 9/9 |
| Real disposable WKWebView database/reload | 15/15 |
| Real owned WebKit DOM fixture | 34/34 |
| Packaged host/popup UI | 74/74 |
| Isolated unsigned Swift 6 arm64 Xcode build | BUILD SUCCEEDED, manifest 0.1.8/native 1.1.8 |
| Actual built host CLI | Valid request preflight without dispatch; two invalid commands refused |
| Packaged resources and manifest | Exact bytes, manifest differs only in version |

The initial contract test incorrectly expected a 24,000-plus-byte escaped emoji payload to fit the independent native transport limit. Both validators correctly refused it. The corrected suite tests raw UTF-8 4,000-unit acceptance, escaped envelope refusal and overlength text refusal independently. The cross-runtime check applies the native byte bound before comparing the JavaScript request validator; it is not a claim that all browser messaging transport limits are identical.

The actual built host ran only validation and deliberately invalid commands; no valid mutation command was dispatched. No new installation, registration, permission grant, production webpage operation or Safari popup automation occurred. Existing native AX multiline failures and real Safari hidden-tab receipt acceptance remain open. A later design for independent native receipt retrieval requires an explicitly evaluated transport; do not infer persistent browser binding from a native callback.

## Reproduction

```sh
L=Integrations/SafariWebEngine
python3 "$L/Tests/native-request-contract-checks.py"
node "$L/Tests/background-routing.test.cjs"
node "$L/Tests/binding-lifecycle.test.cjs"
node "$L/Tests/receipt-journal.test.cjs"
python3 "$L/Tests/run-receipt-journal-fixture.py"
python3 "$L/Tests/run-webkit-fixture.py"
"$L/build-lab.sh" "$PWD/build/lab-0.1.8-new"
```

Local evidence: build/m4-safari-contract-0.1.8.log, build/m4-safari-journal-webkit-0.1.8.log, build/m4-safari-webkit-0.1.8.log, build/m4-safari-lab-build-0.1.8.log and build/m4-safari-lab-ui-0.1.8.log. Build output: build/safari-lab-0.1.8-m4-20261209/DerivedData/Build/Products/Debug/XYZLCUWebLab.app.
