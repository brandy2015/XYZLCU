# XYZLCU 0.14.3 — actual acceptance

## Scope

Base main ce37a80f1d3e51aa5715b53ef9b121b3470f2d57. The two executable version constants and version-sensitive tests are the only code/test differences from the previous main. The release is a freshly built version-only distribution of RC9, not a functional Safari fix.

## Actual checks

| Check | Result |
| --- | --- |
| SwiftPM XCTest | 192/192 |
| Universal Release build | arm64 and x86_64 on both executables |
| Version readback | Core/client 0.14.3 |
| Strict ad-hoc signature | PASS |
| Core selftest | 110/110 |
| Structured protocol and MCP doctor | 68 assertions; PASS |
| Transport/deadline | 25/25 |
| Installer | Existing migration, concurrent installer, interruption, rollback, pair consistency, signature and checkpoint refusal regression PASS |
| Exact source delta | Four version-only files matched to isolated tested source |

Executed on Apple silicon. The initial architecture check used an incorrect lipo option order; the subsequent actual architecture-list and signature verification passed. The existing compiled artifacts and test logs were independently rechecked before release preparation.

The earlier combined submission command was blocked before source or release mutation. Its exact diagnostic is no longer retrievable; the retained call record expired. A subsequent read-only repository check confirmed ADMIN viewer permission, only main on origin, and no existing 0.14.3 tag or release. This is not evidence of GitHub rejecting a release.

The GUI, Lab, actual Safari, ColumnView, launchd, extended workload, minimum OS and Intel runtime gates were not rerun. Their previous open/failing status is unchanged. Lab 0.1.10 remains independent. No installed tool or production website was changed. Stable 0.14.1 remains recommended.

Distribution verification will be recorded only after the exact tagged archive, negative archive tests, isolated installation and published asset readback succeed.
