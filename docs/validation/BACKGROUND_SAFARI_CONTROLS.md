# Background Safari controls — 0.14.2-dev.1

Development candidate on the 0.14.1 base (00a53b5). Not a stable release. Installed 0.14.1 remains unchanged. December 8, 2026, Apple silicon Mac, macOS 27.2, Swift 6.4.2.

## Actual root cause and implementation

Safari's attached NSOpenPanel can use AXBrowser/ColumnView, not the AXOutline/ListView assumed by the previous file-panel implementation. The same-process attached-sheet ownership checks remain. Fixed-control discovery stops at data-view subtrees and uses bounded complete array reads. Column inspection identifies the explicit view and reports whether selection is readable/writable, with a bounded path-evidence sample. The sample cannot authorize an action.

For a regular non-symlink file already present in a column, `file-panel --select-path PATH` requires a unique exact provider file URL and name, reciprocal ownership, readable selection and a writable AXSelectedChildren. Other selected column paths must be real strict ancestor directories. Explicit selection replaces only the selected file list's selection, with fresh state and ownership checks. Unsupported/absent selection readback is not evidence of an empty selection. `--row-select-path` is not supported in ColumnView; the original list-mode route remains. Path aliases such as /var versus /private/var are not inferred or equated. The test fixture uses a non-aliased owned directory in the home directory.

The provider can report AXError -25205 even though its selection changed. The new column route never repeats the setter. It records the provider status and independently reads the exact selection, or reports uncertainty. A successful selection receipt is not file acceptance. `--confirm-path` separately requires the exact proven file path, valid ancestor selections, an enabled AXPress confirmation button and a current transaction. Panel closure is not website upload verification.

Experimental `set-text --via ax-selection` (named background session, explicit whole-field selector only) uses AXSelectedTextRange and AXSelectedText, with exact UTF-16 original/range/selected-text and replacement readback. It is an explicit route, not a fallback following an uncertain AXValue write. No focus changes, HID, PID input, clipboard, app activation, hidden browser injection, new TCC authorization or private browser endpoints. Do not adopt it for a production textarea until the provider and independently read application content are verified.

## Validation

- SwiftPM debug compilation and 158 IdentityProof tests passed, including additional real-directory/duplicate-path/other-file policy coverage.
- Original initial full panel discovery exceeded a 30-second test command timeout. Subsequent bounded discovery completed.
- The first column acceptance attempt with a system path alias was correctly refused. The home-path attempt showed provider status -25205 despite actual file selection. After explicit readback handling, the fresh home-path AppKit fixture passed all 11 checks, including exact PNG selection, wrong-file denial, independent AppKit URL/callback evidence and confirmation. The fixture did not become frontmost. The alternative column row setter was safely refused. ListView acceptance has not been rerun on this host after the change; it is not a fully verified universal release.
- Local WKWebView fixture: 6 checks passed, 1 failed. The unchanged-value no-op and readonly-control protection passed. A real multiline replacement dispatched but exact value readback failed, and independent fixture DOM readback showed unchanged text and zero input events. No replay. This is a failed web-text acceptance, not a solution for Safari multiline input.
- Real M6 Safari window with the Mac 1.0.1 review draft: the exact locally verified screenshot was selected in ColumnView, provider status -25205, and exact provider path read back. The upload confirmation remained disabled even on a subsequent independent inspection. The panel was cancelled and the page still displayed its original screenshot count. No screenshot uploaded, no multiline metadata changed, no review submission, no forced disabled-control action. Sampled foreground/pointer did not change.

Raw fixture reports and the real Safari receipts remain in the local development checkout's ignored build directory. They are not distributed because they contain local paths and process/window metadata.

## Remaining work

WebKit's background behavior cannot be corrected by silently replaying an uncertain AX call, focusing the user interface, or forcing an unavailable native button. A separate, explicitly authorized website-scoped Safari Web Extension using Apple's documented native messaging may provide a browser-specific route; build and test it as a distinct opt-in integration. For App Store Connect operations, the official API supports version-localization metadata and screenshot assets with separately authorized API credentials, independent of the foreground application. Neither alternative has been implemented or authorized in this candidate.

Official references:
- https://developer.apple.com/documentation/safariservices/messaging-between-the-app-and-javascript-in-a-safari-web-extension
- https://developer.apple.com/documentation/safariservices/managing-safari-web-extension-permissions
- https://developer.apple.com/documentation/appstoreconnectapi/app-metadata
- https://developer.apple.com/documentation/appstoreconnectapi/uploading-assets-to-app-store-connect
