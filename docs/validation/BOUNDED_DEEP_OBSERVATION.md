# 0.14.0-dev.8.3 bounded deep observation

Date: 2026-12-07; Apple silicon MBP. Base a204022f8505572d45c222293a121e7515a6b93a.

## Scope
- Deep search main queue admits at most 12,000 distinct nodes; exact counted child slices, at most 2,048 children per parent. Legacy descendant static-caption search retains depth 3, per-candidate 100-node and cumulative 24,000-node budgets. Explicit ordinal may stop after its complete preceding prefix, which is not a uniqueness proof.
- Separate metadata from children; metadata IPC failure and unknown process/window ownership are errors. A complete successful wait-text traversal is required for absence in a resolved target. A bound target that cannot be resolved is not proof of absence. An unbound app-not-found gone route retains its historical behavior.
- Window resolution reads a bounded array and rejects duplicate matching IDs or geometry candidates. Legacy geometry fallback applies only when no exact ID match exists and candidate ID is unavailable; geometry is not exact window identity.
- Legacy coordinate fallback admits at most 1,200 nodes / 20 levels; nearby search 300 nodes / 4 levels; legacy scrollbar geometry arrays bounded. Geometry may be unavailable; coordinate matching is not an exhaustive identity proof.
- Fingerprint sample at most 120 nodes and 1,024 Swift Characters per field, explicit prefix only. Child IPC failures invalidate sample. It is not a whole-process memory budget; very large metadata fields can still be returned by the provider, and characters are not bytes.
- Deadline checks between traversal steps and before counted array IPC; synchronous AX calls are not preempted. No forced worker termination or lock release. No dependency, platform, permissions or production changes. Older unused helpers and other legacy full-array paths remain subject to later audit.

## Actual acceptance
Final Debug build:
| Suite | Pass | Skip | Fail |
| --- | ---: | ---: | ---: |
| IdentityProofTests | 138 | 0 | 0 |
| Transport/command/batch | 25 | 0 | 0 |
| bounded-deep-search | 9 | 0 | 0 |
| bounded-legacy-ax | 8 | 0 | 0 |
| bounded-press-search | 8 | 0 | 0 |
| bounded-scroll-search | 8 | 0 | 0 |
| focus-reads | 10 | 0 | 0 |
| agent-sessions | 33 | 0 | 0 |

76 GUI checks passed, no skip/failure. CLI/MCP focus policy passed separately. First iteration of deep search fixture also passed 9/9. New test confirms present/absent text in ordinary focused window, invalid/insufficient unbound deep budget refusal, exact native button counter change, 2,100-button tree refusal before additional press and false gone, both bound and unbound. One shell orchestration attempt failed before running tests due to unquoted zsh equals expansion; rerun completed all suites.

Reproduction:
    swift test --filter IdentityProofTests
    python3 -B scripts/transport_deadline_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu
    python3 -B scripts/focus_policy_test.py .build/debug/xyzlcu-core
    for suite in bounded-deep-search bounded-legacy-ax bounded-press-search bounded-scroll-search focus-reads agent-sessions; do
      python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --$suite
    done

## Remaining gates
No Release/universal rebuild of dev.8.3, stalled-provider test, hard synchronous IPC isolation, Intel runtime test, traditional native menu acceptance, scheduler, full soak or public release. A previously emitted optional forced-cast warning site was rewritten to a typed local after its existing CF type check; zero-warning Release status has not been established. No stable installation replaced.
