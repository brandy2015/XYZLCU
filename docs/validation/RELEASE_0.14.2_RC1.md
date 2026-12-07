# 0.14.2-rc.1 acceptance (not stable)

2026-12-07; Apple silicon MBP. Universal arm64/x86_64 build, strict ad-hoc signatures and matching core/client versions. No compiler warning observed in build log. Existing minimum macOS 13 unchanged.

159 Swift Debug unit tests; Release 110 selftest, 68 structured assertions, 25 transport and 25 isolation routing passed. MCP config, framing (1000 ordered ping requests), focus policy and installer checks passed. Actual stable 0.14.1 pair upgraded to candidate, rolled back and upgraded again in an isolated prefix; no production replacement. New checkpoint downgrade guard verified with disposable state.

| GUI suite | Pass | Skip | Fail |
| --- | ---: | ---: | ---: |
| agent-sessions | 32 | 1 | 0 |
| agent-stress | 42 | 0 | 0 |
| bounded-async-path | 5 | 0 | 0 |
| bounded-deep-search | 9 | 0 | 0 |
| bounded-legacy-ax | 8 | 0 | 0 |
| bounded-legacy-menu | 9 | 0 | 0 |
| bounded-observe | 9 | 0 | 0 |
| bounded-popup-search | 6 | 0 | 0 |
| bounded-press-search | 8 | 0 | 0 |
| bounded-scroll-search | 8 | 0 | 0 |
| command-deadline | 6 | 0 | 0 |
| diff-retry | 6 | 0 | 0 |
| file-panel | 12 | 0 | 0 |
| focus-reads | 8 | 2 | 0 |
| focus | 19 | 1 | 0 |
| isolated-wait-text | 15 | 0 | 0 |
| lock-capture | 9 | 0 | 0 |
| popup-selection | 7 | 0 | 0 |
| range-controls | 11 | 0 | 0 |
| scheduler | 36 | 0 | 0 |
| table-rows | 15 | 0 | 0 |
| web-controls | 12 | 0 | 0 |

22 Release suites: 292 passed, 4 skipped, 0 failed. Skips were external desktop/pointer observations, not passes. 50-client stress passed 42 checks; set-text end-to-end sample p95 224.7 ms, max 235.23 ms including contention/readback. Not a long-duration soak or SLA.

Real disposable GUI-domain launchd candidate registered without automatic startup, kickstarted from private path, returned matching PID and service metadata, refused submission (Accessibility-at-start=false), stopped and unloaded. No actual AX operation via launchd. No TCC changes. Direct native fixture AX actions passed. System-service permission and actual production-path AX validation are still release gates.

Opt-in metadata-only checkpoint preserves state and order, requires exact plan reattachment and explicit resume; raw payload persistence and full reverse migration are not implemented. See [checkpoint contract](SCHEDULER_CHECKPOINT.md). No power-loss guarantee, durable auto-resume, live critical memory-pressure verification, Intel hardware or notarization. Long-duration stress is outstanding. Stable 0.14.1 remains installed. Do not mark 0.14.2 stable.
