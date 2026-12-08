# Safari Web Engine Lab — 2026-12-08

Initial checkpoint: development branch, isolated experimental integration 0.1.0. Previous 0.14.2-dev.1 AX changes are the branch baseline; installed 0.14.1 remains unchanged. Initial unsigned validation is recorded below. The later signed-build checkpoint is at the end of this document.

Environment: Apple silicon M6-1, Xcode 27.2 (27B52), Swift 6.4.2 toolchain, Swift 6 language mode for the new host/extension, macOS 13 deployment target. Compile target arm64; Intel execution and older deployment systems are untested.

## Distinct validation levels

- Real local WKWebView, nonpersistent data store, private loopback HTTP listener, disposable owned HTML, window not ordered front. Result: 18/18. The page reported visibilityState=hidden; exact three-line Unicode value; one input and one change notification, both untrusted; original DOM focus unchanged. Rejected nonlab origin, wrong document token, stale value, readonly/password/file fields, duplicate ID, replay and expired/revoked bindings. A controlled page reversion was not reported as success. This validates the shared text protocol in WebKit, not Safari extension transport or third-party form persistence.
- Node mock of extension background APIs: 14/14. Covered explicit popup authorization, nonlab and second binding rejection, pinned inactive-tab routing, wrong tab/document rejection, unsupported operation, moved/closed/navigated tab invalidation, native disconnect, stale disconnect and revocation during identity read. These are mocked browser APIs, not live Safari tab operations.
- Apple Safari Web Extension Packager produced a separate macOS Xcode project. Initial build failed because the generated parent bundle ID did not prefix the embedded extension. Corrected the specific generated target ID in the reproducible build script. A subsequent guard wrongly treated Xcode's trailing-comma project format as strict JSON; removed that inappropriate check and retained exact identifier verification plus Xcode build validation. Initial fixture compiler rejected the old callback syntax for callAsyncJavaScript; switched to the actual async interface. Final unsigned Xcode build succeeded, embedding the expected extension; verified actual host and extension Bundle IDs and byte equality of six extension resources. Manifest contains only nativeMessaging and loopback host permission. No external messaging allowlist or all_frames scope.
- Existing AX stable installation was checked again: xyzlcu 0.14.1. No production App Store Connect screenshot, description, review submission or territory change.

The local logs are retained in ignored build/. No local document tokens, browser session information or command contents are committed.

## Remaining acceptance blockers

The signed containing app and extension must be enabled by the user with the appropriate Safari website permission. No automatic grant or bypass. The native port envelope and real Safari delivery are unverified. A live test must establish exact target and independent business readback, including inactive tab and foreground/pointer observations, before any production scope proposal. The containing-app command line carries synthetic test data only. This branch does not implement an App Store Connect API client or upload files. A separate official API integration is the preferred route for store assets/metadata when explicitly authorized credentials are available.

## Official references

- https://developer.apple.com/documentation/safariservices/messaging-between-the-app-and-javascript-in-a-safari-web-extension
- https://developer.apple.com/documentation/safariservices/managing-safari-web-extension-permissions
- https://developer.apple.com/documentation/appstoreconnectapi/uploading-assets-to-app-store-connect

See [lab reproduction and permission workflow](../../Integrations/SafariWebEngine/README.md).

## Signed development checkpoint — M6, 2026-12-08

Added optional manual signing with an existing Apple Development identity. No provisioning updates or signing account changes. The actual arm64 build used Xcode 27.2 / Swift 6 language mode / macOS 13 deployment target. Host and extension identifiers verified, same development team, codesign --verify --deep --strict passed, both retained Hardened Runtime and App Sandbox. Actual entitlements were sandbox and debug get-task-allow only; no app groups, user-selected files, network client/server or library-validation exception. All six embedded web resources were matched to source. Xcode's local development build registered the lab extension with macOS; read-only pluginkit inspection confirmed the exact lab path. The generated bundle version is 1.0, distinct from the web manifest 0.1.0. This is not a distribution archive.

Runtime findings: the initial Storyboard-dependent command entry exited without JSON. A separate command entry point eliminated that lifecycle dependency, exposing a SafariServices state callback on an XPC queue that triggered a MainActor executor assertion (SIGTRAP). Explicit Sendable closure annotation alone did not fix the imported UI-actor callback. The actual SDK exposes stateOfSafariExtension(withIdentifier:) async throws; a Swift 6 typecheck and subsequent signed rebuild succeeded. The async path returned real stateReadback:true, enabled:false. The UI controller also uses this async path, and the native delivery callback copies the error result before crossing to the main queue. No unsafe Sendable conformance, disabled isolation checks or security changes.

Reproduced signed state checks with Tests/signed-status-checks.py: signed bundle/scope check, three independent official state queries, malformed status arguments, malformed command, disabled extension guard all passed. Native delivery was not attempted in the disabled state. Repeated existing real hidden WebKit test 18/18 and mocked background routing 14/14, both passed. The local stable xyzlcu still reports 0.14.1. No other website access, screenshot upload, live native message, Safari permission change or review submission.

Current user action: enable only XYZLCU Web Engine Lab in Safari Settings > Extensions on M6. After explicit enablement, test the disposable loopback page, grant that site access, bind a document and verify the native-to-browser message and actual DOM value with an inactive tab. Registration and a disabled state readback are not evidence of live Safari editing.

## Explicit settings presentation checkpoint — M6, 2026-12-08

Added the one-time --xyzlcu-lab-open-settings command, calling the SDK-confirmed official async showPreferencesForExtension API. Signed Swift 6 rebuild succeeded. Disabled-state regression repeated successfully, including new invalid-settings-arguments rejection. Official presentation callback returned SETTINGS_OPEN_REQUEST_COMPLETED, verified:false; separate actual Safari AX inspection found the Extensions settings window and the exact XYZLCU Web Engine Lab 0.1.0 entry. Subsequent official state query returned stateReadback:true, enabled:false. No checkbox was toggled, no website permission granted, no production page edited, and stable XYZLCU remains 0.14.1. The command is an explicit initial-setup UI action, not a background mutation mechanism. Await user enablement of this specific lab extension before actual Safari transport testing.

## Approved brand small-icon checkpoint — M6, 2026-12-08

The exact approved 64px RGBA PNG was transferred and its SHA-256 matched the full source archive. Generated 16/32/48px derivatives with sips (no enlargement). Four extension manifest/action icon sizes and four populated native AppIcon source slots, plus the host's natural-size 64px image, were integrated. Signed Swift 6 arm64 rebuild at the original registered path succeeded. Strict deep signature, original identifiers, team, sandbox and Hardened Runtime verified; actual host AppIcon.icns and Assets.car present, all four embedded manifest images byte-match source. Official Safari state readback before and after: enabled=true. Actual scoped ScreenCaptureKit screenshot of the Safari Extensions settings showed the new colorful icon in the list and details, checkbox still checked. The screenshot was visually inspected; it is retained privately in ignored build/. No global pointer or frontmost application change during capture. No site permission grant, control-engine behavior change, or store operation. Installed stable CLI remains 0.14.1.

The full 1254px master and 128–1024px native source slots are not on M6. A separate exact-archive source importer and the full approved resource bundle are available for a later complete import. The importer is not a signed-build or Safari acceptance claim; the full archive has not been applied. The stable CLI is not an application bundle and its executable signatures remain untouched.
