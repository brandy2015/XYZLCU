# XYZLCU 0.14.0 release acceptance

2026-12-07; Apple silicon Mac, macOS 27.2.1, Xcode 27.2 (27B52), deployment target macOS 13 unchanged.

## Evidence and build boundaries

Initial versioned universal Release candidate: 152 Swift Debug unit tests, 25 transport and 25 isolation-routing checks; MCP config/framing, installer fault-injection/rollback and focus policy passed. 22 owned GUI suites initially recorded 259 pass, 18 skip, 1 fail. Initial legacy menu fixture failed because its first menu item was reserved for the application menu. The selftest also failed an outdated MCP schema assertion. Both fixes were verified in Debug; final universal build (code commit 07690e0) changes only selftest assertions, version-test expectations and the menu fixture relative to the initial candidate's behavior. Final Release selftest passed 110 checks and 68 structured identity/consumer assertions. Final menu run first failed a frontmost-change precondition before testing menu operations; independent final Release rerun passed 9/9, including real AX menu click and shortcut, duplicate and oversized menu refusal. Final Release transport (25), isolation routing (25), and focus policy passed again. Strict codesign verification and both arm64/x86_64 slices verified for both binaries. No compiler warning printed in final build log. These are staged acceptance results, not a complete re-execution of every suite on the final binaries.

Replacing the initial menu result with the final successful rerun yields 264 GUI passes, 17 skips, zero failures in the selected suite results; earlier failures above are retained as evidence. Skips are external pointer/desktop observations, not passes.

| GUI suite | Pass | Skip |
| --- | ---: | ---: |
| agent-sessions | 33 | 0 |
| agent-stress | 42 | 0 |
| bounded-async-path | 4 | 1 |
| bounded-deep-search | 8 | 1 |
| bounded-legacy-ax | 7 | 1 |
| bounded-legacy-menu (final Release rerun) | 9 | 0 |
| bounded-observe | 9 | 0 |
| bounded-popup-search | 5 | 1 |
| bounded-press-search | 7 | 1 |
| bounded-scroll-search | 7 | 1 |
| command-deadline | 5 | 1 |
| diff-retry | 5 | 1 |
| file-panel | 12 | 0 |
| focus-reads | 8 | 2 |
| focus | 18 | 2 |
| isolated-wait-text | 14 | 1 |
| lock-capture | 8 | 1 |
| popup-selection | 6 | 1 |
| range-controls | 10 | 1 |
| scheduler | 21 | 0 |
| table-rows | 15 | 0 |
| web-controls | 11 | 1 |

50-client stress: 8 concurrent slots, 150 claims, 144 refused claims, 40 independently verified writes, 93 typed busy denials, 50/50 namespace cleanup. Stress phase 8.61 seconds; not a long-run soak or production SLA.

## Scope

The released implementation is dev.1–12. Resident scheduling, additional response-aware interaction pacing, arbitrary mutation cancellation, real critical memory-pressure delivery, power-loss durability, full TSan/Instruments/long-run tests, Intel hardware runtime and Developer ID notarization remain outstanding. No change to dependency or deployment targets. Local signatures match the existing ad-hoc installation scheme. No permission changes are required or implied.

Reproduce with ./build.sh, swift test --filter IdentityProofTests, scripts/selftest.sh, scripts/install_pair_test.py, scripts/mcp_config_test.py, scripts/mcp_line_framing_test.py, transport_deadline_test.py, read_isolation_transport_test.py, focus_policy_test.py and identity_integration_test.py using the suite names above.
