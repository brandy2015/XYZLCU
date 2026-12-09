# Safari Web Engine Lab 0.1.1 — December 9, 2026

Development candidate only. Not a production Safari multiline fix, a CLI release, or an App Store Connect metadata update. Base ef7205c5b4e4c285f088802f4fc0c6d583182ab1; branch feature/safari-weblab-verified-text-20261209. M6-1 Apple silicon, macOS 27.2.1, Xcode 27.2, Swift 6 language mode, macOS 13 deployment target. Installed CLI remains 0.14.2-rc.5.

## Changes

- Add exact, read-only verifyText requests, with a fresh request ID and the same temporary tab/window/document binding. The operation disallows a mutation value and returns comparison status, not actual field text. The existing 128-request session ledger is shared across reads and writes.
- Keep one replacement dispatch. Sample the original authorized DOM node after bounded waits of 0, 40 and 120 ms, rejecting changed binding, changed node identity, unavailable field, or mismatched value. No mutation retries. Short observation is not proof of indefinite stability or remote persistence.
- The owned loopback fixture displays an independent report of synthetic notes, event counts and document visibility. Add delayed rollback and node replacement fixtures. No production webpage access.
- Extend the native host dispatch envelope for verification only. Retain loopback-only manifest scope and the existing explicit user-bound lab workflow.

## Actual verification

| Check | Observed result |
| --- | --- |
| Hidden real WKWebView | 27/27; exact three-line Unicode replacement; hidden visibility; input=1, change=1, trusted=0; no focus change |
| Independent read verification | Match, mismatch, wrong token, extra value, replay, no content disclosure, no extra events all passed |
| Delayed 65 ms rollback | Detected as OUTCOME_UNCERTAIN; actual text reverted; no replay |
| Replaced DOM node with matching value | Detected as OUTCOME_UNCERTAIN |
| Mocked browser routing | 16/16; verify routed as read, not write, including invalid mutation-field refusal |
| Xcode unsigned Debug build | BUILD SUCCEEDED; both bundle identities and six embedded resources matched; minimum macOS 13 |
| Xcode Apple Development Debug build | BUILD SUCCEEDED; strict deep signature, matching existing team, hardened runtime, sandbox, entitlement allowlist and six resources verified |
| Safari extension state | New signed build's first official state query unavailable, subsequent query enabled=true; old bundle query unavailable; two registered paths with same extension ID observed |
| Native invalid arguments | Invalid status arguments and malformed base64 request refused |
| Real Safari bound document / native message / site persistence | Not executed; user-bound owned fixture required |

The first signed entitlement verification helper used an incorrect codesign output form and could not parse its output; using the existing project's verified entitlement extraction form resolved the diagnostic. No signing or entitlement changes were made to force verification.

The build registered a second development bundle path under the same extension ID. The official enabled state is not proof that the expected manifest is executing in a Safari tab. Resolve identity by inspecting the actual registered extension and explicitly binding the owned local fixture; do not alter permissions or claim actual delivery solely from enabled state. No automatic enablement, site grant, production-site mutation or review submission occurred.

## Reproduce

```sh
node Integrations/SafariWebEngine/Tests/background-routing.test.cjs
python3 Integrations/SafariWebEngine/Tests/run-webkit-fixture.py
Integrations/SafariWebEngine/build-lab.sh "$PWD/build/safari-weblab-new"
```

See the lab README for the separate signed development and explicit live acceptance workflow. Use Apple public native messaging APIs; a delivery callback is not the DOM receipt or an external business-state receipt. The current lab remains restricted to the synthetic loopback page. No authority for broader site editing, credential access, file upload or submission was added.

Official API: https://developer.apple.com/documentation/safariservices/messaging-between-the-app-and-javascript-in-a-safari-web-extension
