# M62 file-panel and selftest follow-up — 2026-12-07

## Baseline and scope

- Official XYZLCU v0.13.0, commit e0d27149345d6530b5322dad201f12adaf78ffbd, remains installed in the user bin directory. No global input policy, permission, production app or store metadata change.
- Local development branch: fix/m62-file-panel-selftest-20261207. Candidate uses the existing 0.13.0 version string and is not an official published release.
- The old core selftest incorrectly required legacy foreground flags on new, strictly scoped MCP schemas. The shell suite also retained four 0.12.2 version checks and omitted worker_status from read-only tool annotations. The candidate verifies exact scoped argument sets, additionalProperties=false and annotations, while retaining the previous generic policy assertions.
- The existing ListView outline path is retained. The additional path recognizes one attached, owned ColumnView browser containing exactly one writable AXList. It resolves provider file-reference URLs through Foundation, requires exact absolute regular-file paths and preserves the separate enabled confirmation and ownership checks. It deliberately refuses ambiguous multiple columns and unsupported views; it does not use keyboard/mouse or activation fallback.

## Actual validation

- Universal arm64/x86_64 candidate compilation succeeded.
- 117 IdentityProof tests passed, including ambiguity and actual local file-reference URL tests.
- Core selftest passed 110 checks (13 screenshot regression checks). CLI/MCP, strict-lock and global-input denial tests passed; 68 structured identity/consumer transport assertions passed.
- Live Safari App Store Connect, attached native file panel in the locked document: original v0.13.0 could cancel the search sheet and navigate to Documents without changing the pointer or foreground process. Its contents inspection refused the AXBrowser/AXList layout. Candidate inspection successfully identified the single-column provider.
- The staged, hash-verified Chinese iPad inventory PNG was requested through the candidate's AXSelectedChildren route. Provider returned -25205 even though a subsequent independent inspection verified the exact selected filename and absolute path. No selection retry was issued. The confirmation button remained disabled. No confirmation or web upload was sent.
- The owned AppKit file-panel fixture failed on both installed v0.13.0 and this candidate on M62. Fixture-only tree diagnostics showed an AXBrowser containing nine AXList columns, outside the single-column scope. This is an existing baseline limitation; the full native panel acceptance suite is not passed on this host.
- The candidate remains a project-local build. Do not label the native file-panel change fully validated or publish/install it as a replacement release without resolving its native acceptance limitations. The official installed pair and rollback backup were not replaced by this candidate.

## Remaining engineering work

Design a proven active-column/ancestor-chain selection route or a scoped native view-mode transition, with an owned fixture for multi-column layouts. Separate provider return status from independently observed selection; never retry a possibly completed action automatically. A disabled provider confirmation remains a refusal. Verify actual native acceptance and website upload independently.

The live App Store Connect sheet has an exact approved PNG selected, but no upload was confirmed. The original PNG and its uniquely named staging copy have matching SHA-256 88056ae3e71027b9b252aa39daf4b3a33f52177cc08ef5206ee0dbf700ff5f5e.

## Follow-up — tested multi-column and explicit native open candidate

This section supersedes the earlier single-column-only and uninstalled status.

- Resolve the active ColumnView list from the provider's selected directory ancestor chain and independently observed parent directory, including existing macOS /var directory aliases. Require unique owned column, exact provider file paths, bounded traversal, and no ambiguous selected file. Prune file contents when discovering panel chrome; preserve outline handling.
- The new explicit CLI file-panel --open-path PATH / MCP open_path invokes only the exact owned native ColumnView file item's AXOpen action, with an enabled provider name field, regular non-symlink path, unchanged selected row and transaction checks. It never presses a disabled confirmation button or creates keyboard/mouse events. A native provider may return an error after a real action. Record its status and independent readback; do not replay. Sheet closure does not itself prove acceptance, and an accepted native panel is not website upload verification.
- Universal arm64/x86_64 build and signatures verified. 118 unit tests, 110 core checks, CLI/MCP/global-input refusal tests and 68 structured transport assertions passed. Final owned native file-panel integration: 16 passed, 0 skipped, 0 failed. Exact PNG acceptance callbacks, wrong-file refusals, invalid paths, filtered TXT remaining unaccepted, cancellation and a second PNG from empty selection verified. A filtered TXT may still show an enabled confirmation button; actual native acceptance is the oracle. An earlier test encountered unrelated discrete input and refused dispatch; traversal optimization retained the contention gate.
- Live Safari: the original selected 16-bit RGB PNG returned -25205 and the sheet remained open; exact path and 0/10 screenshots were re-observed. Safely cancelled that sheet. Preserved the original PNG and converted an identical-sized 2064x2752 8-bit JPEG without alpha (SHA-256 9ecd19e097f022eafb78a40ba5e5b60893e6f31913e08c5e60c64797f820d18a). A newly opened sheet with empty selection accepted the explicit JPEG item action; AXOpen returned -25205 but the sheet closed. App Store Connect subsequently showed the precise filename and 1/10 Chinese iPad screenshots for the Home Inventory CPP; reload plus locale/device selection verified persistence and disabled Save. No review submission.
- The successful Safari call observed Safari already frontmost before dispatch (external state change); the program did not activate Safari or move the pointer. The owned background AppKit fixture passed, but live Safari background acceptance remains unproven. Image encoding, fresh sheet and foreground state changed between live attempts; do not claim any single factor is the root cause.
- The tested candidate pair is now installed on M62 using install_pair.py, same 0.13.0 version string (local fix, not an official 0.13.1). Both installed binary signatures and byte equality against build artifacts verified. Installed core selftest 110 passed. Official previous pair is retained under .local/bin/.xyzlcu-install/active/previous; verified prior SHA-256. No new permissions, global input fallback, review submission, production app changes or installation on other machines.
