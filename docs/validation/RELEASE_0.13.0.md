# 0.13.0 release validation

2026-12-07, authorized Apple silicon MBP, macOS target 13 unchanged.
Final versioned source Debug build: 115 Swift unit tests; 11 range,
12 web, 15 table, 33 agent-session, 12 file-panel, 18 focus and 6
diff-retry integration checks passed. Total 222 passed, 2 skipped,
0 failed. CLI/MCP focus policy passed. Both skips were external
pointer/desktop changes during the focus fixture. The earlier 50-client
bounded soak is separate evidence, not included in this total.

Latest changes: AX timeout configured on the exact action element,
250 ms request observed 255.02 ms with -25204 on an owned slow fixture.
The recipient subsequently completed once; uncertain replay refused.
Five budget tests validate decoded pixel count, overflow and retained
keys within 96 MiB/four entries. Five frame-state tests include
1,000 concurrent operations and dropping late frames after stop/fail.
Actual diff retry and full/thumbnail baseline reuse passed. No real
continuous live-stream fault injection or Thread Sanitizer verification.
No whole-command hard deadline, arbitrary drag, full web compatibility,
or proof of leak/race freedom. No actual App Store Connect mutation.

Local test logs: /tmp/xyzlcu-0130-final-*.log.
Reproduce with swift test --filter IdentityProofTests, focus_policy_test.py,
and identity_integration_test.py suites range-controls, web-controls,
table-rows, agent-sessions, file-panel, focus, diff-retry using the
candidate core and owned fixtures.
