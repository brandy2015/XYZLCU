# Safari Web Engine Lab — 2026-12-08

Status: development branch, isolated experimental integration 0.1.0. Previous 0.14.2-dev.1 AX changes are the branch baseline; installed 0.14.1 remains unchanged. No stable release, signature, installation, Safari enablement or production data mutation.

Environment: Apple silicon M6-1, Xcode 27.2 (27B52), Swift 6.4.2 toolchain, Swift 6 language mode for the new host/extension, macOS 13 deployment target. Compile target arm64; Intel execution and older deployment systems are untested.

## Distinct validation levels

- Real local WKWebView, nonpersistent data store, private loopback HTTP listener, disposable owned HTML, window not ordered front. Result: 18/18. The page reported visibilityState=hidden; exact three-line Unicode value; one input and one change notification, both untrusted; original DOM focus unchanged. Rejected nonlab origin, wrong document token, stale value, readonly/password/file fields, duplicate ID, replay and expired/revoked bindings. A controlled page reversion was not reported as success. This validates the shared text protocol in WebKit, not Safari extension transport or third-party form persistence.
- Node mock of extension background APIs: 14/14. Covered explicit popup authorization, nonlab and second binding rejection, pinned inactive-tab routing, wrong tab/document rejection, unsupported operation, moved/closed/navigated tab invalidation, native disconnect, stale disconnect and revocation during identity read. These are mocked browser APIs, not live Safari tab operations.
- Apple Safari Web Extension Packager produced a separate macOS Xcode project. Initial build failed because the generated parent bundle ID did not prefix the embedded extension. Corrected the specific generated target ID in the reproducible build script. A subsequent guard wrongly treated Xcode's trailing-comma project format as strict JSON; removed that inappropriate check and retained exact identifier verification plus Xcode build validation. Initial fixture compiler rejected the old callback syntax for callAsyncJavaScript; switched to the actual async interface. Final unsigned Xcode build succeeded, embedding the expected extension; verified actual host and extension Bundle IDs and byte equality of six extension resources. Manifest contains only nativeMessaging and loopback host permission. No external messaging allowlist or all_frames scope.
- Existing AX stable installation was checked again: xyzlcu 0.14.1. No production App Store Connect screenshot, description, review submission or territory change.

The local logs are retained in ignored build/. No local document tokens, browser session information or command contents are committed.

## Remaining acceptance blockers

A legitimately signed containing app and extension must be enabled by the user with the appropriate Safari website permission. No automatic grant or bypass. The native port envelope and real Safari delivery are unverified. A live test must establish exact target and independent business readback, including inactive tab and foreground/pointer observations, before any production scope proposal. The containing-app command line carries synthetic test data only. This branch does not implement an App Store Connect API client or upload files. A separate official API integration is the preferred route for store assets/metadata when explicitly authorized credentials are available.

## Official references

- https://developer.apple.com/documentation/safariservices/messaging-between-the-app-and-javascript-in-a-safari-web-extension
- https://developer.apple.com/documentation/safariservices/managing-safari-web-extension-permissions
- https://developer.apple.com/documentation/appstoreconnectapi/uploading-assets-to-app-store-connect

See [lab reproduction and permission workflow](../../Integrations/SafariWebEngine/README.md).
