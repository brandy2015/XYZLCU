# Bounded AX observation — 0.14.0-dev.2

The compact AX tree, observe, and content-first discovery now read node
metadata without materializing AXChildren. Child discovery uses a count
and an ordered prefix slice of at most 256 children, also limited by
remaining distinct-node admission capacity. Content-root discovery admits
at most 2500 nodes; the compact projection admits at most 5000. Deduplication
occurs before scheduling; the queue/stack and admission set are bounded.
The existing content search depth 12 and caller-selected compact depth
remain intentional projection limits. Duplicate references are not added
to the projection. This is not exhaustive pagination of every child.

Child-cap truncation, admission exhaustion, and failed required metadata
or child-array reads report resourcePartial=true. Observe also reports
truncated=true and suppresses snapshot tokens and unchanged claims on
resource-partial observations. Ordinary complete projections preserve
the existing snapshot digest protocol. A caller's ordinary output-item
or depth restriction still defines the projection, not an exhaustive
application observation. Compact output includes a resourcePartial
diagnostic if discovery or traversal encountered a resource limit.
A web-only discovery with no matches and resource-partial traversal
refuses to assert absence of a web area.

This change is observation-only. Do not use a truncated observation to
establish uniqueness, nonexistence, or authority to mutate. Existing
mutation searches, async path resolution, legacy full AX dump, app
window arrays, and provider IPC timeout behavior are not made bounded
by this patch. A node-count limit does not cap total process memory or
wall-clock execution. No global input or permission change is introduced.

## Actual acceptance

2026-12-07, authorized Apple silicon MBP:
- 122/122 unit tests, including duplicate/cycle admission and 100000
  synthetic candidate admissions into a 2500-node budget.
- CLI/MCP focus policy and MCP framing regression passed.
- Final bounded-observe integration: 9 passed, 0 skipped, 0 failed.
  The owned native view contains 300 buttons; the observed projection
  visited 259 nodes and returned 250 wide-view labels, with partial
  status and no snapshot token. Both compact window and content-first
  observation reported the resource limit. No button action occurred.
- Focus read regression: 9 passed, 1 skipped, 0 failed. Old references
  and old window output rejected after a binding switch. The skip
  was the externally changing pointer/foreground comparison.

Earlier fixture attempts failed because the initial AX projection
was still settling, and an option value in the compact CLI invocation
was interpreted as an app hint. Bounded read-only stabilization and
an explicit fixture PID with default output count were used in the
final test. The unrelated CLI parsing issue is not fixed here.

Reproduce using owned disposable fixtures only:
    swift test --filter IdentityProofTests
    python3 scripts/focus_policy_test.py .build/debug/xyzlcu-core
    python3 scripts/mcp_line_framing_test.py .build/debug/xyzlcu-core
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --bounded-observe
    PYTHONDONTWRITEBYTECODE=1 python3 scripts/identity_integration_test.py .build/debug/xyzlcu-core --focus-reads
