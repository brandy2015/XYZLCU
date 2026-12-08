# XYZLCU main integration — 2026-12-08

## Sources and scope

- M62 Apple silicon; Xcode 27.2 (27B52), Swift compiler 6.4.2. Existing SwiftPM tools 5.9 and macOS 13 deployment target retained; no dependency or global toolchain change.
- Remote main baseline 00a53b5 (0.14.1). 45 remote refs including main: 35 non-main refs already ancestors, nine additional refs represented by four maximal tips.
- Scheduler RC4 234bd59; MCP doctor 36cd37d; Safari lab 2029f73 (including background Safari controls); M62 file panel 26388b4. All original histories are retained by merge ancestry. The local old main is also an ancestor.
- The two file-panel implementations overlap. Use the M62 active-column proof and explicit native item action with current bounded chrome/column array reads, deadline wrappers, exact closed MCP schema and independent state verification; no global input fallback or automatic retry. Keep outline route and file path restrictions. Preserve Safari lab as a separate explicitly permissioned loopback-only experiment.
- The candidate uses a distinct 0.14.2-rc.5 source version to avoid conflating new binaries with the tagged RC4. No new release tag, installation, production daemon/service change or Safari authorization change. Historical stable/RC4 evidence is not reassigned to the new candidate.

## Actual validation

| Check | Result |
| --- | --- |
| SwiftPM Debug build and XCTest | 175 passed, 0 failures |
| Universal Release core/client | arm64 + x86_64; both report 0.14.2-rc.5; strict ad-hoc signature verification passed |
| Core selftest | 110 checks including 13 screenshot regression checks; no GUI actions |
| CLI/MCP policy | Passed strict lock and global input refusal; 68 structured identity/transport assertions |
| MCP doctor | Real isolated binary, handshake, focus_status, registration, client routing and mcp-config checks passed |
| Transport/command deadlines | 25 passed |
| Read isolation routing | 25 passed |
| Scheduler metadata backup | Passed private audit, byte-exact backup, digest, lock and malformed/symlink refusals |
| Scheduler native fixture | 38 passed, 0 skipped, 0 failed |
| File panel native fixture | 14 passed, 0 skipped, 0 failed; provider exposed ListView/outline |
| Safari routing | Node test runner: one test file passed, zero failures; mock transport only |

First compilation detected a missing argument label in MCPDoctor.swift. The subsequent test run exposed an incorrect ping response fixture and out-of-bounds tool-error fixture because a notification has no response. Corrected the call and test indices and reran the complete XCTest suite. Existing compiler warnings are not hidden. The native fixture used only disposable owned test files/windows; the current installed pair was not replaced.

## Outstanding before release

Integrated ColumnView multi-column and explicit item-open paths were not exercised by this ListView run. Earlier native ColumnView validation and the previous single JPEG acceptance on M62 are separate historical records, not new integration results. No live third-party Safari operations or extension permissions changed. Real launchd AX, full broad GUI rerun, multi-hour mixed workload, Intel hardware runtime, notarization and production installation remain outstanding. Do not label this integration a stable release. Local logs are in the integration directory, not committed with local paths or process metadata.

Branch-specific README evidence URLs are pinned to original commit IDs before cleanup so deleting merged branch names does not invalidate evidence. Retain all tags and release artifacts.
