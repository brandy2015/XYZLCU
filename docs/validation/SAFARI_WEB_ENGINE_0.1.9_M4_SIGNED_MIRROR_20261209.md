# M4 signed Safari Lab 0.1.9 receipt mirror — 2026-12-09

Base source: `ff5007d7b6f5dd326d3180713137a75aa7c16f32`, branch `codex/m4-ax-verification-20261209`.

After the user requested the next signed-mirror validation stage, built a separate arm64 Debug Lab with the existing Apple Development identity and explicit `--receipt-mirror` option. macOS 27.2.1 (26B131), Xcode 27.2 (27B52), Swift 6.4.2, Swift 6 language mode; macOS deployment target 13.0. No new signing identity, provisioning update, developer portal registration, production application install, website permission change, or forced extension election.

## Actual observed results

| Check | Result |
| --- | --- |
| Prior registered Lab | Native 1.1.7; official enabled=true, one read |
| Signed 0.1.9 build | BUILD SUCCEEDED (19.99 s) |
| Manifest/native version check | 0.1.9 / 1.1.9 |
| Strict deep signature verification | Passed |
| Host and extension | Correct distinct bundle IDs, same existing team, Apple Development, Hardened Runtime, App Sandbox |
| Shared-container entitlement | Exact single dedicated team-prefixed receipt group on both targets, matches Info.plist |
| Debug signing | get-task-allow present, not a distribution archive |
| Network and selected-file entitlements | No native client/server network or selected-file access, no disabled library validation |
| Packaged resources and manifest | Exact source bytes; nativeMessaging and original loopback-only top-level content scope |
| Automatic development registration | Two records: 1.1.7 and 1.1.9 |
| Initial official Safari state after build | enabled=null, SFErrorDomain code 1, 4 reads, exit 1 |
| Later official state sample | enabled=true, 3 reads, identifier-only |
| Signed host's actual random UUID query | RECEIPT_NOT_FOUND, exit 1, verified=false, bindingVerified=false, automaticRetry=false |
| Installed XYZLCU core/client | Both 0.14.2-rc.7, unchanged |
| Focus | No active default focus session |

The actual signed host's query did not return RECEIPT_MIRROR_DISABLED or RECEIPT_MIRROR_UNAVAILABLE. The existing code checks signed group configuration and entitlement, resolves the group container and opens its directory before lookup. This confirms the host-side group access and missing-UUID lookup path on M4; it does not prove that the extension has published a receipt, or that an existing receipt can be recovered from a real Safari operation.

## Remaining live gate

Xcode registered the new signed bundle automatically. Both native versions remain registered. SFErrorDomain code 1 was initially observed, and a later official state read succeeded. The identifier-only state API does not establish which version is serving browser requests. Do not remove or elect a version by force, modify Safari consent, or send a page command based on enabled=true alone. A fresh browser-to-native version challenge must match manifest 0.1.9 and native 1.1.9 before explicit owned-page binding. The binding response must report receiptMirrorConfigured=true.

Use a new nonce-specific owned two-tab fixture, independent before/after page evidence and a fresh UUID. Only after the exact binding, hidden target and visible unchanged decoy are proven, dispatch one synthetic replacement and independently query the exact UUID through the signed host. A distinct verifyText command has its own UUID. Absence or uncertainty never permits replay. No actual live Safari mutation or extension-to-native publication was performed in the signed-build checks. Old signed Lab remains available for rollback; no new stable release.

## Evidence and sources

Local build log: build/m4-safari-lab-signed-mirror-0.1.9.log.
Read-only signed host result: build/m4-safari-lab-signed-mirror-lookup-0.1.9.json.
Signed bundle: build/safari-lab-0.1.9-m4-signed-mirror-20261209/DerivedData/Build/Products/Debug/XYZLCUWebLab.app.
The previous 254 aggregate fixture checks remain evidence for the same source, not signed live Safari end-to-end proof.

Apple's official documentation supports native messaging and app-group sharing; macOS team-prefixed groups do not require a new provisioning profile:
- https://developer.apple.com/documentation/safariservices/messaging-between-the-app-and-javascript-in-a-safari-web-extension
- https://developer.apple.com/documentation/xcode/accessing-app-group-containers
- https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.application-groups
