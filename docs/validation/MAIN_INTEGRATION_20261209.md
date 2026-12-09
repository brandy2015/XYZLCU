# Main integration — 2026-12-09

M6-2, Xcode 27.2 (27B52), Swift 6.4.2. Fast-forward from 23f3679 to b21219e; the diagnostic tip ef7205c is an ancestor of the Safari Lab feature tip. All four development commits are retained. Core Sources, Package.swift, Tests and build.sh are unchanged.

| Verification | Result |
| --- | --- |
| Swift package XCTest | 175 passed, 0 failures |
| Native arm64 Swift package Release build | Passed |
| Swift 6 Safari state policy | 8/8 |
| Mocked browser routing | 21/21 |
| Independent owned WebKit loopback fixture | 27/27, exact notes readback verified |
| Unsigned development Safari Lab Xcode build | Passed, manifest 0.1.3 and native 1.1.3 verified |
| Manifest comparison | Only version changed; permissions identical |

The old AX multiline failures and Safari registration/live-transport blockers remain documented; this integration does not establish live Safari editing or third-party website compatibility. No installed CLI, Safari consent, website grants, release tags or published binaries were changed. The isolated unsigned build is not a signed or notarized distribution. Intel build/runtime and full release acceptance were not rerun.

Logs: /tmp/XYZLCU-Merge-20261209.P2yNoS on M6-2 (temporary). Earlier signed development and Safari state observations are recorded in [0.1.3 diagnostics](SAFARI_WEB_ENGINE_0.1.3_20261209.md).
