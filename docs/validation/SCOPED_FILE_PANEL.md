# Attached file panels and scoped AX transactions — 0.12.3-dev.2

Base: 04bece1, native popup development candidate. This is not a published release.

## Commands

- Inspect: xyzlcu file-panel
- Select a sidebar location: xyzlcu file-panel --location "Desktop"
- Select a unique row by exact displayed name: xyzlcu file-panel --filename "review.png"
- Select by provider-proven absolute path: xyzlcu file-panel --select-path "/absolute/path/review.png"
- Expand a directory row if the provider exposes writable AXDisclosing: xyzlcu file-panel --expand-path "/absolute/path/folder"
- Confirm exactly one selected regular non-symlink file: xyzlcu file-panel --confirm-path "/absolute/path/review.png"

Bind the original document window first; do not bind the transient panel. One action per command. The MCP file_panel tool accepts location, filename, select_path, expand_path or confirm_path, mutually exclusive. Inspect with no action. Read back the provider path before confirmation. Confirmation only reports native panel acceptance and closure; the destination website must be verified independently. Do not repeat an uncertain dispatched action.

## Safety and concurrency

The open-panel identifier, explicit parent/child links, process and visible window owner are mandatory. The document and attached panel can have different CG window IDs. File names are not path proof: AXURL/AXDocument from the selected row and its name cell must provide one exact file URL. Reject absent, conflicting or mismatched paths; reject symlinks and directories at confirmation. Expanded rows may be exposed by AXRows/AXDisclosedRows and require reciprocal ownership. Directory disclosure never presses the upload button.

Focused synchronous write commands share the lock used by focus start/switch/stop across CLI and daemon. Fail busy rather than queue uncertain work. Existing private async popup press worker retains its independent session and element checks. Independent simultaneous window sessions, async-worker lifetime coordination, and multi-agent routing are not implemented here.

ScopedAXTransaction samples frontmost process, pointer, target bounds and discrete event counters before a mutation; only proven AX popup/panel routes use this additional decision. Unrelated passive pointer/foreground changes outside the background target can proceed when discrete counters and target state are stable. Discrete key/click/drag/scroll events, unknown bounds, target activation and uncertain state still cause refusal. Explicit --assert-no-contention remains global and strict. The legacy contention field remains a global observation; scopedActivity describes the pre-dispatch scoped decision. Sampling cannot attribute all events or exclude brief/interleaved activity; it is not a guarantee of uninterrupted multi-agent operation. No additional permissions or global event fallback.

## Real host validation

On the Apple silicon MBP, using the existing Safari window binding and Accessibility authorization:
- Native attached sheet recognized; separate internal control window IDs supported.
- Sidebar changed Downloads to Desktop with verified AXSelectedRows.
- Exact screenshot-folder row selected; provider absolute path obtained from its name-cell subtree.
- Folder disclosure AXDisclosing changed to true and verified. Safari did not expose nested PNG rows, even through AXRows/AXDisclosedRows. The requested nested absolute path was refused without posting input.
- To exercise a regular file on a visible row, copied the already-approved lifetime review PNG to a uniquely named desktop file, checked byte equality and original dimensions (1320x2868). Exact file selection and provider path readback succeeded. Native confirmation returned panelClosed true; the destination subsequently showed the review image and Saved. No review submission. The staged duplicate is retained; original files unchanged. Monthly/annual screenshots are not claimed uploaded.
- Native panel actions observed no pointer or frontmost application changes; passive-motion tolerance is unit-tested, not verified under active screen-share interaction.
- Prior popup candidate was verified on real Safari. Updated passive-activity logic in this candidate is covered by deterministic tests; further live menu and multi-window tests remain.

97 IdentityProof tests passed in debug before final packaging; check the final build logs and focus-policy suite for packaging-time results. No Intel hardware execution or general custom web popover support claimed.

## Follow-up: selected row versus confirmation state

On 2026-12-06 the annual and monthly subscription screenshot controls opened attached Safari panels. Both selected the exact approved PNG with matching provider AXURL, but OKButton AXEnabled was false. For annual, the row AXSelected and name-cell AXSelected were true, the name cell and filename text field were enabled, and the outline AXFocused was false. An explicit AXFocused experiment was accepted by the provider but did not change the readback; that experiment was removed. No disabled button or alternate file-acceptance action was invoked. PNG/JPEG, sidebar reselection and same-byte image substitution did not resolve the disabled control. Root cause is not established.

Inspection now distinguishes selected path from an enabled confirmation control and provides diagnostic AX state (no extra file content). The file-panel --cancel option is a separate verified dismissal route, mutually exclusive with other actions and covered by the same transaction lock; real Safari cancellation closed the annual sheet without upload. The monthly sheet is left open with the approved file selected. Existing lifetime image was previously saved; no additional upload or review submission in this follow-up.

## Follow-up: native AppKit fixture and explicit row selection

Development candidate 0.12.3-dev.3 introduces --row-select-path PATH (MCP row_select_path), an explicit alternative to outline AXSelectedRows. The exact provider path and same-process reciprocal ownership must be verified, the expected file must be regular and not a symlink, and no different selected row may be replaced. It only sets AXSelected on a writable row and reads back the result; it never confirms or presses an alternate acceptance action.

A disposable, isolated NSOpenPanel integration mode is available via:
    python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --file-panel

The fixture has a PNG-only open panel and reports the actual AppKit URLs, selection delegate callbacks and completion response. Both outline and row setters were independently accepted by the real fixture, including file confirmation. The initial fixture assertion mistakenly compared /private/var and /var spellings; the test now compares the known disposable fixture file using resolved paths, without changing the production authorization policy.

Live Safari monthly subscription selected the exact screenshot via AXSelected. The returned scopedActivity was unrelatedPassiveActivity with global contention true, confirming that passive pointer movement outside the background scope no longer prevents this proven AX action. App Store Connect's confirmation control nevertheless remained disabled. The actual underlying Safari/provider reason is not established. Neither monthly nor annual screenshot has been accepted; the previous lifetime screenshot remains saved. No foreground activation, new permissions, forced confirmation or review submission was performed.

## M62 local 0.13.0 follow-up

See [actual multi-column and upload validation](M62_FILE_PANEL_FOLLOWUP_20261207.md). ColumnView uses exact provider paths and a proven active ancestor chain. Explicit --open-path PATH (MCP open_path) is separate from --confirm-path; it invokes only the proven native item action and does not press a disabled confirmation control. Verify exact receiving-app acceptance separately, including when AX returns an error. The local patched build passed the native fixture and one real foreground Safari upload; real background Safari acceptance is not established.
