# Safari Web Engine Lab 0.1.4 — transport diagnostics and exact multiline evidence

2026-12-09, M6-2, Apple silicon, base 82a6e76. Core RC7 was already published as a pre-release at 09:04:01Z, source 82a6e7687495faf729183d3d7aaebca472e783b2. The core implementation, installer, stable 0.14.1 and existing release artifacts remain unchanged. This is an independent development Lab, not a fix for production Safari or XYZShare.

## Current blocker reproduced

Using independent owned WKWebView fixtures and the actual RC7 Release binary, AXSelectedText replacement passed six setup/negative checks and failed the multiline write; AXValue passed five setup checks and failed the multiline write. Both had exact DOM mismatch and zero input events; foreground and pointer unchanged, zero global events. No fallback/replay. This reproduces the prior behavior but does not identify the internal WebKit cause.

## Changes

- An explicit popup diagnostic connection obtains a fresh native identity challenge and creates a native port without binding or accessing a tab. The containing app accepts --xyzlcu-lab-probe UUID; the official enabled-state guard remains, and it dispatches a nonce-only message once. The browser records the nonce separately from text receipts. A port object and native callback alone are not evidence of browser delivery.
- Strict flat/nested envelopes, optional matching native message names, fresh tab checks around binding, disconnect invalidation and uncertain receipt handling. If a mutation transport call fails, record uncertain attempted dispatch, not a safe retry. A stale reply cannot verify an invalidated binding.
- Reject CR and single-line LF writes that DOM text controls cannot represent exactly. For textarea LF writes, verify original node and exact value after input before change; stop on synchronous replacement, rollback or revocation. No extra mutation, no focus or global input. The original five-minute explicit owned-document binding, bounded replay ledger and loopback-only scope remain.
- SDK reference: https://developer.apple.com/documentation/safariservices/messaging-between-the-app-and-javascript-in-a-safari-web-extension. Real Safari's actual envelope still needs observation.

## Observed results

| Check | Result |
| --- | --- |
| Mocked extension routing | 31/31 |
| Owned hidden WKWebView | 32/32, independent DOM report verified |
| Swift 6 state policy | 8/8 |
| Unsigned Xcode build | Passed (initial 0.1.4 checkpoint) |
| Final Apple Development build | Passed; manifest 0.1.4 / native 1.1.4; strict signature, sandbox, resource equality and unchanged permissions verified |
| M6-1 existing 1.1.3 | Two registrations observed; official state unknown after four reads, SFErrorDomain 1 |
| M6-2 new signed candidate | One registration observed immediately after build; four separate enabled-state queries succeeded first attempt |
| Invalid native probe arguments | Refused |
| One actual native diagnostic dispatch | DELIVERY_CALLBACK_ONLY, verified:false |
| Actual Safari popup nonce receipt | Not observed |
| Real Safari authorized inactive-tab write and separate readback | Not performed |

The hidden fixture covers Chinese, English, Japanese, joined emoji, leading spaces, blank lines, trailing LF, read-only and stale control refusals, independent verification, and synchronous node replacement with no stale change event. Mock routing is not real Safari transport. No production browser page was edited, no website permission granted, no extension was manually enabled or old registration removed. Xcode registered the development bundle normally; enabled state was observed, not granted by this task. The existing Safari page on M6-1 was preserved.

## Signed development archive

M6-2 local ignored build output:
build/safari-lab-0.1.4-development-20261209/XYZLCUWebLab-0.1.4-development.zip
SHA-256: 8d4cc6c71dc1ecf06006376bf675985f7169be1494e16d01fff64ce88c69d641.
Archive checksum and extracted bundle signatures and versions passed. Do not register additional copies merely to extract/test the archive. This is Apple Development signing, not Developer ID distribution/notarization, not an XYZShare signing package. No public Lab release or installed core upgrade.

## Live acceptance gate

Use the existing verified 1.1.4 Lab on M6-2, not M6-1's production page. In Safari's extension popup, explicitly choose **Connect diagnostic port**. Verify identity, then run the containing app with --xyzlcu-lab-probe followed by a newly generated UUID once. Read status must show NATIVE_PORT_PROBE_RECEIVED with that exact UUID and manifestVersion 0.1.4. If missing, unknown or stale, stop and inspect; do not replay an uncertain write. The read-only probe is separate from webpage authorization.

Only after successful transport evidence, open the owned loopback fixture, explicitly grant its local site access if required, and bind that exact test tab from the popup. Send one synthetic LF multiline replacement and a distinct read-only verifyText request. Compare the page's own independent report. Preserve the foreground app, target identities and normal permission workflow. Actual third-party site compatibility is not inferred and requires separate authorized validation.

Evidence directory on M6-2 (temporary): /tmp/XYZLCU-SafariLab04-20261209.0QyiXk. Key logs: routing-final.log, webkit.log, state-policy.log, lab-signed.log, signed-state.json, signed-probe.json and both ax-* fixture reports.


## Live Safari permission gate observed — follow-up on M6-2

The existing signed 1.1.4 bundle and single PluginKit registration were rechecked; the official enabled-state query returned true on its first attempt. Safari itself was running. A new disposable owned loopback page with a unique title was opened using the normal LaunchServices URL route without requesting foreground activation. Its independent page-side HTTP report recorded the initial synthetic text, zero input/change/trusted events, and visible document state. The exact owned textarea was also found via read-only Accessibility.

An isolated named focus session selected the owned Safari window. The exact unique XYZLCU Lab toolbar button was pressed once through AXPress; the action receipt explicitly remained unverified, with unchanged foreground application and mouse position. Subsequent read-only inspection of the original window proved that Safari had displayed its native website-access consent popover, not the Lab HTML popup. The actual prompt requested access to 127.0.0.1 and offered Allow for One Day and Always Allow on This Website (localized labels: 允许1天 / 在此网站上始终允许).

This is a concrete additional blocker: official extension enablement does not establish website access. No permission button was pressed, no site-access setting was changed, no real native browser-port receipt or text mutation was attempted, and the initial page evidence remained unchanged. A temporary loopback fixture with a bounded lifetime was used only on M6-2; the App Store Connect page on M6-1 was not operated on. The owner may grant one-day access to the disposable local test site using Safari's normal UI if desired. After an explicit grant, confirm the actual Lab popup and native identity, then perform a fresh nonce-only probe before any test binding or multiline replacement. If the temporary server has expired, start a new owned fixture with the documented --serve-only command. No production-site authorization or capability is inferred.


## Authorized live Safari multiline acceptance — follow-up, 2026-12-09

The owner granted temporary access to the local test origin in Safari's normal UI. A fresh disposable loopback fixture was opened on M6-2; the actual extension HTML popup was observed instead of the prior permission prompt. The signed 0.1.4/native 1.1.4 build was unchanged. The first toolbar press reported AXError -25204 and concurrent pointer movement; independent inspection established the popup had opened, so that action was not replayed. Subsequent scoped actions completed without contention, pointer movement or foreground activation.

| Live acceptance | Observed result |
| --- | --- |
| Browser-to-native identity challenge | Matched |
| Explicit diagnostic connection | PORT_OBJECT_CREATED, not yet delivery proof |
| Nonce-only native dispatch and actual Safari popup receipt | Matching exact UUID, NATIVE_PORT_PROBE_RECEIVED, manifest 0.1.4 |
| Explicit owned document binding | Exact tab, window, URL and document token matched |
| One native replaceText request | VERIFIED_DOM_VALUE, verified=true, changed=true, dispatched=true |
| Independent page report | Exact synthetic text with LF line breaks, input=1, change=1, trusted=0 |
| Distinct native verifyText request | VERIFIED_DOM_VALUE, verified=true, changed=false, dispatched=false |
| Foreground and pointer during verified popup actions | ChatGPT remained foreground, no cursor movement |
| Inactive Safari tab mutation | Not accepted; target remained visible, no write dispatched |

Synthetic text: Line one / 第二行 🌐 / Line three, separated by literal LF. The popup's complete JSON was read using the existing scoped AX value command, not the truncated tree preview. The page itself independently posted bounded boolean equality and event-count evidence to its private loopback fixture server. The distinct read request matched the exact original target and did not change event counts. This establishes real background-app text replacement on an explicitly authorized owned Safari document whose tab was selected and visible. It does not establish background-tab editing, persistence after reload, trusted keyboard events or third-party website save behavior.

A separate fresh target was bound to test inactive-tab behavior. The planned AX tab selection was stopped before dispatch because AXEnabled was unavailable. Opening the earlier disposable test URL normally did not switch the active tab; the page's own visibility report remained visible. No second write was sent. Both explicit bindings were revoked and both named focus reservations were released. The original AXValue and AXSelectedText failures remain unresolved; this success is via the separately authorized Safari Lab extension, not an AX fix. No new runtime changes, expanded permissions, install into production, release upload, XYZShare build or App Store Connect submission.

Evidence: [sanitized live acceptance record](SAFARI_WEB_ENGINE_0.1.4_LIVE_EVIDENCE_20261209.json). The original temporary fixture logs were recorded on M6-2 in /tmp/XYZLCU-SafariAuthorized-20261209.Ga8Rff and /tmp/XYZLCU-SafariHidden-20261209.xy7Uh7. The record contains synthetic content, matched request IDs, page evidence and scope, not the live binding token or user browsing data.


## Two-document inactive-tab evidence gate — follow-up

M6-2: signed native 1.1.4 and manifest 0.1.4 were rechecked, and a fresh owned target was successfully bound. The independent page reported its original synthetic value, zero input/change/trusted events, and visible state. The normal background URL-open request for a distinct local decoy did not produce a selected decoy page or any decoy evidence; the Lab popup remained open. The target remained visible. No replacement request was issued. The binding was explicitly revoked, focus reservations were removed, and the temporary loopback server was stopped. This is a failed setup-coverage gate, not evidence that an inactive-tab replacement fails.

Added Integrations/SafariWebEngine/Tests/live-pair-fixture.py, a reusable bounded loopback-only two-document fixture. A normal explicit Open decoy tab link permits manual setup after binding the target. Each document reports its own instance ID, event sequence, visibility, exact synthetic comparison and event counts. The server neither edits text nor grants browser authorization. The pre-write checker rejects absent hidden evidence, reload/mixed document instances, sequence gaps, visible-again targets, changed decoys and noninitial values. The post-write checker requires exactly two hidden target event reports with exact synthetic value and input/change counts 1/0 then 1/1; the visible decoy must remain unchanged. These are independent page-evidence checks, not native-receipt authentication. The synthetic HTTP selftest passed; the new reusable fixture has not yet completed actual hidden-tab Safari acceptance.

Use the manual two-tab procedure in the Lab README. Preserve existing permission, identity, expiry, uncertain-outcome and no-replay restrictions. No core/extension runtime, signed binary or published version changed. No third-party page or XYZShare operation was performed.


## Hidden Safari document mutation observed — follow-up

M6-2, same signed Lab 0.1.4/native 1.1.4. The earlier manual fixture expired without a decoy load; no action was dispatched against that session. A new owned pair from the committed live-pair-fixture.py was loaded. After exact target binding, the unique owned Open decoy tab AXLink exposed enabled:true and was pressed once through the existing scoped AX route. Independent records showed the original target transitioned visible -> hidden and the decoy was visible with its initial value. An initial native-window preflight failed while the window title had not been confirmed; no write was sent. A subsequent read-only window observation and fresh preflight positively matched the decoy title, original native window ID and Safari PID. The selected decoy was in the same native window.

One synthetic replaceText request was dispatched. The native callback reported DELIVERY_CALLBACK_ONLY, verified:false. The independent page checker passed: the same original hidden document instance had the exact target value (Chinese, English, Japanese, joined emoji, blank line, leading spaces and trailing LF), input=1, change=1, trusted=0. The visible decoy instance and entire evidence record were unchanged. The target remained hidden on the post-write observation. No extra replacement was issued.

However, reopening the Lab popup on the selected decoy and reading status produced receipt:null, target:null, nativeConnected:false about 160.7 seconds after the recorded binding. The original binding was no longer observable before its nominal five-minute lifetime. The exact cause (background context restart, port loss, or another lifecycle event) was not proven. The write receipt could not be matched; the planned separate verifyText was therefore NOT dispatched. The page-side mutation and target isolation have been observed, but complete hidden-tab end-to-end acceptance has NOT passed. Do not replay the write or restore a stale binding to obtain a receipt. The initial window preflight refusal preceded the sole dispatch and is not an uncertain mutation retry.

The verified scoped link and status actions left ChatGPT foreground and did not move the pointer. These are point-in-time action observations, not a continuous foreground monitor. The original AX multiline paths remain unresolved. Focus reservations were released and the disposable fixture stopped. No production website was accessed, no additional permission granted, no runtime or installed binary was changed, no stable promotion or XYZShare submission.

Evidence: [hidden-document acceptance record](SAFARI_WEB_ENGINE_0.1.4_HIDDEN_EVIDENCE_20261209.json). The independent checker passed for the actual hidden document; the extension receipt and distinct readback remain open. Next investigate native-port and nonpersistent background-context lifecycle, preserving explicit authorization, no automatic rebind or replay, and no site scope expansion. A receipt should be distinguishable from a live binding; retain failure/uncertainty evidence without retaining or renewing authority.
