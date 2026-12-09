# Safari Web Engine Lab 0.1.3 — bounded state discovery and native identity

2026-12-09, M6-1, macOS 27.2.1, Xcode 27.2. Base b74253196934bf63db37d91e23545a7e7c27fbf2. CLI 0.14.2-rc.5 unchanged. This candidate does not establish production Safari multiline support.

## Actual problem and implementation

- LaunchServices background launches of the exact 0.1.2 containing app produced 3/5 enabled results and 2/5 SFErrorDomain code 1 failures. Changing launch mechanism alone did not eliminate the error.
- New SafariStateReadPolicy repeats only read-only SFErrorNoExtensionFound discovery, at most three additional attempts after 150, 300 and 600 ms. It terminates on disabled state, unrelated error, exhaustion or cancellation. The host must still obtain a real enabled state before native dispatch; dispatch is never repeated. Existing 10-second command deadline remains.
- Browser native identity challenge uses official sendNativeMessage and the native extension handler's own bundle identity and manifest version. The background route checks request UUID, identifier, manifest version and native marketing/build version; mismatch or unavailability refuses binding. The Check native version popup action does not authorize a tab or write.
- Exact previously allowed loopback route, explicit user binding and existing DOM/replay protections remain unchanged. No production website permission was added.
- The 0.1.3 candidate was rebuilt in the existing signed development path with native version 1.1.3. Previous 0.1.2 signed bundle ZIP verified; SHA-256 74ae7d289d0af035d7a54c528ac8d9db35aa59cc2a7779e379d41c5336184a01.

## Actual results

| Check | Observed result |
| --- | --- |
| Swift 6 state retry policy | 8/8 |
| Mocked browser routing | 21/21 |
| Hidden real WebKit | 27/27 |
| Xcode Apple Development build | BUILD SUCCEEDED |
| Both bundle versions, manifest, strict signature, sandbox and loopback permissions | Verified |
| Official Safari state, 12 separate command invocations | 7 enabled, 5 unknown |
| First attempt / bounded recovery | 6 / 1 |
| Exhausted error | 5 invocations, four reads each, SFErrorDomain 1 |
| Invalid status arguments / malformed request | Refused |
| Live Safari native identity handshake, user-bound tab, write and independent readback | Not performed |

Preferred PluginKit entry is native 1.1.3. Old native 1.0 registration remains. The state recovery policy mitigates one observed failure, not the registration root cause. All five exhausted samples remain explicitly unknown.

The old signed 0.1.0 bundle remains in place. A separate verified rollback archive was made at build/weblab-010-before-user-cleanup/XYZLCUWebLab-0.1.0-signed.zip, SHA-256 b497809ed5d05d22d909ee12a9889ef928ac2a3826c5e8530fb79aaefbe04d42. No old registration was forcibly removed, no extension election changed and no browser permission was granted. Safari remains on App Store Connect; no metadata was edited.

## Next acceptance

1. Owner reviews Safari Settings > Extensions. Distinguish old 0.1.0 and current 0.1.3 by their detailed versions; remove only the obsolete development copy via the normal app/extension lifecycle after checking the backup. Do not remove the current build or alter unrelated extensions.
2. Confirm exactly one intended registration, the official enabled state, and the live popup's Check native version receipt. If the identity remains ambiguous, stop before binding.
3. Authorize only the owned disposable loopback fixture in Safari and explicitly bind that page. Send one synthetic multiline replacement followed by a distinct read-only verifyText request. Compare the independent fixture report. No automatic grant or replay.
4. Treat successful live fixture acceptance separately from production site authorization and validation. No claim of App Store Connect compatibility yet.

Apple official native messaging reference: https://developer.apple.com/documentation/safariservices/messaging-between-the-app-and-javascript-in-a-safari-web-extension
