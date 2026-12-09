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
