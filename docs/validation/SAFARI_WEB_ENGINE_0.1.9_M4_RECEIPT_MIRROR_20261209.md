# Safari Lab 0.1.9 — optional native historical receipt mirror (M4)

Date: 2026-12-09. Branch: `codex/m4-ax-verification-20261209`. Base: `eb7fbcde2cb4740721c9e532ca95fd254a11f826`. Manifest 0.1.9 / native 1.1.9. This is an unpublished development candidate. The registered Lab remains native 1.1.7 and the installed XYZLCU core/client remain 0.14.2-rc.7.

## Design and boundaries

Apple documents native messaging plus app groups for data sharing between a Safari web extension and its containing app. macOS team-prefixed group identifiers can be authorized through the normal code-signing configuration. References:
- https://developer.apple.com/documentation/safariservices/messaging-between-the-app-and-javascript-in-a-safari-web-extension
- https://developer.apple.com/documentation/xcode/configuring-app-groups
- https://developer.apple.com/documentation/xcode/accessing-app-group-containers
- https://developer.apple.com/documentation/safariservices/optimizing-your-web-extension-for-safari

The optional native mirror publishes only a committed terminal browser-journal row, after the IndexedDB completion transaction. Exact fields contain schema, context and request UUIDs, operation, timestamps and strictly validated terminal receipt. No target, tab/window ID, URL, document token, selector, field name, old/new text, pending command or binding authority. Native identity must report the optional capability before a new explicit binding captures it. The mirror acknowledgement is separate from DOM evidence. Missing or malformed acknowledgement is unknown (stored=null); it cannot downgrade a committed DOM receipt or authorize retry. No automatic publication of historical records on background restart. A process can terminate between journal commit and mirror publication, so a missing native receipt does not establish non-dispatch.

The native store accepts at most 32 terminal records with a bounded 65,536-byte snapshot. Exact retained UUIDs are idempotent only for identical records; conflicting records refuse. Oldest accepted terminal record is evicted at capacity; this is bounded historical retention, not a replay ledger. Cross-process writer lock and private regular files, no symlink following, bounded read, complete validation, fsync of staging data and atomic rename preserve complete snapshots. Corruption fails closed. Atomic visibility is not a power-loss durability guarantee. Read-only lookup never creates snapshot or lock files and never sends a browser message. The OS group-container API governs access and may manage the container itself.

Production lookup uses only the dedicated group from the signed bundle configuration and checks the actual entitlement before calling FileManager.containerURL. No guessed container path, environment override, arbitrary path argument or fallback. The group is disabled by default. The optional --receipt-mirror build flag requires --sign-team and configures only a fresh generated project with one team-prefixed group for the two targets. It does not request provisioning updates or register an app group on the developer portal. No new Safari site permission or permission grant. This opt-in signed build and actual group authorization have NOT been executed; do not represent the synthetic store tests as a signed Safari-to-host end-to-end proof.

## Actual M4 validation

| Check | Result |
| --- | --- |
| Cross-runtime request contract | 43/43 |
| Background routing including optional mirror | 48/48 |
| Binding lifecycle | 9/9 |
| Journal policy | 9/9 |
| Actual owned WebKit IndexedDB | 15/15 |
| Actual owned WebKit DOM | 34/34 |
| Native Swift receipt store in private disposable directories | 18/18 |
| Synthetic generated configuration checks | 4/4 |
| Packaged UI | 74/74 |
| Aggregate checks | 254/254 |
| Isolated unsigned arm64 Swift 6 Xcode build | Passed |
| Actual bundled host query | Default disabled; malformed/missing UUID refused |
| Actual generated project copy | Both opt-in entitlement/Info configurations prepared using synthetic team; no signing |
| Packaged manifest and resources | Manifest differs only in version; default has no mirror group configuration |
| Installed state | One registered Lab 1.1.7; XYZLCU client/core RC7 unchanged |

The 18 native tests include 29 simultaneous separate-process publications, exact lookup, conflicting duplicate refusal, retention, writer contention, interrupted staging, corruption and symlink refusal. The eight added routing cases cover disabled default, exact committed metadata, replay refusal, mirror conflict, stale acknowledgement, timeout, commit failure and background restart. An actual unsigned host invocation of the new query reported RECEIPT_MIRROR_DISABLED; this does not demonstrate a working group.

## Reproduction

```sh
L=Integrations/SafariWebEngine
python3 "$L/Tests/native-receipt-mirror-checks.py"
python3 -B "$L/Tests/receipt-mirror-config-checks.py"
node "$L/Tests/background-routing.test.cjs"
"$L/build-lab.sh" "$PWD/build/lab-0.1.9-new"
```

Only after explicit approval for the new shared-container capability and a fresh signed development build:

```sh
"$L/build-lab.sh" "$PWD/build/lab-0.1.9-receipt-mirror-new" --sign-team TEAMID --receipt-mirror
```

Replace TEAMID with the actual existing development team. Verify both signatures, bundle versions and exact entitlements before any live test. Keep explicit owned-loopback binding, independent DOM equality/event evidence, and query a fresh request UUID using the containing executable's `--xyzlcu-lab-receipt UUID` command. A historical receipt is not current binding, independent page readback or production-site acceptance. Do not replay an uncertain request. Actual signed mirror delivery, context lifecycle acceptance and original AX multiline failure remain open.

Local evidence: build/m4-safari-routing-0.1.9.log, build/m4-native-receipt-mirror-0.1.9.log, build/m4-safari-{contract,journal-webkit,webkit,binding,journal-policy,lab-build,lab-ui}-0.1.9.log. Default unsigned build: build/safari-lab-0.1.9-m4-20261209/DerivedData/Build/Products/Debug/XYZLCUWebLab.app. Configuration-only copy: build/safari-lab-0.1.9-m4-config-qa/XYZLCUWebLab. No production install or authorization change.
