# Background WebKit text regression — 2026-12-09

Diagnostic branch only; not a fix, release, or installation. Base: main 23f36796a916ebf9792524bb3ccf6cfcd55e79e2 (0.14.2-rc.5). macOS 27.2.1, Apple silicon, Xcode 27.2. Stable installation remains 0.14.1.

## Independent reproduction

SwiftPM debug build completed on the test machine. Each route used a separately launched owned WKWebView fixture and a fresh named focus session. No global events, foreground activation, shared clipboard, permission changes, external website writes or alternate-route replay.

| Route | PASS | SKIP | FAIL | Independent DOM verification |
| --- | ---: | ---: | ---: | --- |
| Existing AXSelectedText replacement | 6 | 0 | 1 | Text unchanged, zero input events |
| Direct AXValue replacement | 5 | 0 | 1 | Text unchanged, zero input events |

The direct AXValue route reproduced the same exact-readback failure reported on a Safari description field. The fixture textarea was enabled and not focused; this observation is not proof of the underlying WebKit cause. Both routes preserved the decoy field and neither activated the fixture. Both failures were reported rather than replayed. The new direct-route test is a distinct fixture run, not a fallback.

## Reproduce

From the checkout on macOS with the project's existing Accessibility permission:

```sh
swift build --jobs 4
CORE="$(swift build --show-bin-path)/xyzlcu-core"
python3 scripts/identity_integration_test.py "$CORE" --background-text
python3 scripts/identity_integration_test.py "$CORE" --background-ax-value
```

Run the commands separately. Both suites currently exit nonzero on the observed provider. The fixture reports are local and excluded from publication; they contain transient process and window metadata.

## Release gate

Do not label the existing rc.5 build as a Safari multiline fix or install it as a solution to this issue. Keep exact target identity, named-session scope, transaction gates, foreground yielding and independent application-state verification. A supported site-specific browser integration requires separately authorized site access and its own acceptance test; the existing Safari lab is limited to its owned test page. No permission expansion or production browser operation is part of this branch.

