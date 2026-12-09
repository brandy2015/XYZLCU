# M4 AX verification and provider diagnostics — 2026-12-09

Local source branch: `codex/m4-ax-verification-20261209`. Baseline main commit `268f9590036fffb83660a80515f8c504bd4d58e9`, unpublished UI candidate 0.14.2-rc.8. M4 Apple silicon, macOS 27.2.1 (26B131), Xcode 27.2 (27B52), Swift compiler 6.4.2. This branch does not change the deployment target, package tools version, installed 0.14.2-rc.7 pair, published tags or Safari Lab permissions.

## Observed production issue and bounded corrections

The installed RC7 previously returned Deep AX ownership unavailable for WordPress and Safari toolbar searches. The previous public error combined provider PID lookup failure and a different PID. There is insufficient evidence to declare the actual provider PID or window relationship for those refused elements. The new diagnostic retains error code 5 and the incomplete-search refusal, and adds a hint distinguishing AXError, invalid PID, foreign PID and unproven window association. No foreign process is accepted, no unknown subtree is skipped by the changed function, and no global or PID input fallback is added.

Named AXValue text writes previously compared Swift strings by canonical equivalence and accepted one matching value sample without rechecking the field's own window relationship after dispatch. The shared verifier now compares exact UTF-16 code units, requires three consecutive matching readback samples separated by the existing polling interval, and refuses an unavailable sample or a mismatch after an initial match. A whole-field exact no-op sends no setter. The direct write checks field/window identity and enabled state before and after reading the value, rechecks writable state before dispatch, and revalidates the value and selection before and after the existing insertion-caret write. AXSelectedText replacement uses the same exact stable readback policy. No alternate mutation is sent on ambiguous return, stale scope, or failed verification. A bounded AX readback is not proof of website persistence.

## Actual Debug validation on M4

- SwiftPM `swift test --jobs 4`: 187 XCTest cases, zero failures. Six new tests cover provider PID classification, exact Unicode and line endings, delayed matching, transient rollback and unavailable readback.
- Debug core selftest: ok=true, 110 checks including 13 screenshot regression checks.

| Owned fixture suite | PASS | SKIP | FAIL |
| --- | ---: | ---: | ---: |
| named-ax-text | 8 | 0 | 0 |
| bounded-deep-search | 9 | 0 | 0 |
| background-ax-value | 6 | 0 | 1 |
| background-text | 6 | 0 | 1 |

Native text fixture independently verified exact decomposed/composed Unicode replacements, no-op receipts, unchanged other document, no global events, and no fixture foreground activation. Bounded deep search verified native button effect, complete presence/absence and budget refusals. The new PID hint classification is unit-tested; the actual Safari production failure was not dispatched again.

Both separately launched WebKit fixtures still fail their multiline write gate: AXValue and AXSelectedText return without a matching DOM value; independent DOM input-event counts are zero, decoy unchanged, no global events, frontmost app and pointer unchanged in the reported command receipts. Exact no-op passes on both routes. This reproduces the earlier RC5 failure on a new machine and source branch; it does not identify WebKit's internal root cause or fix actual Safari multiline editing.

Raw local logs and JSON results are retained under the ignored build/ directory: m4-ax-verification-swift-test-20261209.log, m4-ax-verification-selftest-20261209.json, m4-{named-ax-text,bounded-deep-search,background-ax-value,background-text}-20261209.{log,json}. Earlier failed fixture directories are retained by the harness. These logs are local evidence, not public release assets.

## Reproduction

```sh
swift test --jobs 4
swift build --jobs 4
CORE="$(swift build --show-bin-path)/xyzlcu-core"
"$CORE" selftest
python3 scripts/identity_integration_test.py "$CORE" --named-ax-text
python3 scripts/identity_integration_test.py "$CORE" --bounded-deep-search
python3 scripts/identity_integration_test.py "$CORE" --background-ax-value
python3 scripts/identity_integration_test.py "$CORE" --background-text
```

Each WebKit route uses an independent owned fixture; no replay on an uncertain production target. The last two commands currently exit nonzero. No production WordPress edit, actual Safari write, permission expansion, global event fallback, or release publication is part of this branch. Do not promote/install this branch as a solution to the still-open provider failures. Continue provider-specific research on owned fixtures and the independent explicitly authorized loopback Lab; keep verification and authorization separate.

## Actual Release validation on M4

- SwiftPM arm64 Release build completed in 38.89 seconds, without installation.
- Release core selftest: 110 checks including 13 screenshot regression checks, ok=true.
- Release native exact text fixture: 8 passed, zero skipped or failed.
- Release bounded deep search fixture: 9 passed, zero skipped or failed.
- The installed Client and Core both still report 0.14.2-rc.7. The locally built arm64 binary is not a universal distribution or a published release.
- WebKit multiline failures above were observed in Debug; the Release positive native tests do not close those gates.

Release logs and JSON evidence: build/m4-ax-verification-release-20261209.log, build/m4-ax-verification-release-selftest-20261209.json, build/m4-release-{named-ax-text,bounded-deep-search}-20261209.{log,json}.
