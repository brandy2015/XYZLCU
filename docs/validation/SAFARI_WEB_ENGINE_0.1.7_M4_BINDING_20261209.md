# Safari Lab 0.1.7 — bounded binding and revocation lifecycle

Date: 2026-12-09. Local branch: `codex/m4-ax-verification-20261209`. Baseline: `22d27890b925b475143fcdb090534672de1c3bd0`. Lab manifest 0.1.7 / native 1.1.7. The installed M4 core/client remain 0.14.2-rc.7.

## Reproduced defect

On the unmodified 0.1.6 runtime, a deliberately stalled initial tab query did not settle the binding request. The newly added owned mock returned TEST_HANG rather than BINDING_TIMEOUT (baseline exit 1). Other async boundaries in the same binding path also lacked an overall deadline. A late result must not create a background route after an expired attempt. Unconditional document revocation also cannot distinguish an old document token from a newly bound token.

## Changes and boundaries

- A single monotonic 8-second budget covers explicit binding, initial/current tab reads, native identity, content binding reply and final confirmation. The existing popup has a 10-second observation limit. Check the remaining budget before invoking each operation, after it resolves and before publishing the route. Deadline or transport failure cannot publish a local binding. This is a caller-side deadline, not cancellation of an already delivered content message. A late content reply may leave an orphaned document token, but no background route is published by that timed-out attempt; it cannot authorize native text dispatch.
- Validate tab IDs, window IDs, exact loopback URL and exact four-field target schema, plus current route epoch and port, without widening the permitted site scope.
- Revoke the local route immediately. Observe a bounded 3-second document acknowledgement, distinguish CONFIRMED / UNCONFIRMED / NO_BOUND_DOCUMENT, and keep a late acknowledgement from changing the local route. Content revocation must match the original complete target and document token; pagehide still revokes the local content session. No retries or automatic binding recovery.
- Preserve the 0.1.6 receipt journal and original permissions. No production-site support, permission changes, stable core changes or actual Safari multiline AX fix.

## Actual M4 validation

| Check | Result |
| --- | --- |
| New binding lifecycle mock | 9/9 |
| Existing background routing mock | 40/40 |
| Journal policy | 9/9 |
| Disposable actual WebKit IndexedDB/reload | 15/15 |
| Actual owned WebKit DOM and token revocation | 34/34 |
| Packaged host/popup UI | 74/74 |
| Isolated unsigned arm64 Lab Xcode build | BUILD SUCCEEDED; manifest 0.1.7, native 1.1.7 |
| Packaged resources and manifest | Exact bytes; manifest changes only version |

The deadline mock compresses timer intervals and separately advances a synthetic monotonic clock. Actual WebKit verifies stale-token revocation preserves the newer binding and current-token revocation denies further reads. These are not real Safari extension lifecycle tests. M4's read-only pluginkit query returned no matching extension registration. M6-2's read-only inventory reported the previously registered native 1.1.4 extension and an existing active Safari focus session; no session, extension election or installation was modified there. The new Lab is not installed, signed for deployment or enabled. Earlier native AX WebKit multiline failures remain open; no production webpage write occurred.

## Reproduction

```sh
L=Integrations/SafariWebEngine
node "$L/Tests/binding-lifecycle.test.cjs"
node "$L/Tests/background-routing.test.cjs"
node "$L/Tests/receipt-journal.test.cjs"
python3 "$L/Tests/run-receipt-journal-fixture.py"
python3 "$L/Tests/run-webkit-fixture.py"
"$L/build-lab.sh" "$PWD/build/lab-0.1.7-new"
```

See UI_REFRESH_20261209.md for the packaged UI fixture procedure. Local ignored logs: build/m4-binding-lifecycle-before-20261209.log and build/m4-{binding-lifecycle,safari-routing,safari-journal-policy,safari-journal-webkit,safari-webkit,safari-lab-build,safari-lab-ui}-0.1.7.log. Build at build/safari-lab-0.1.7-m4-20261209/DerivedData/Build/Products/Debug/XYZLCUWebLab.app. UI report at build/safari-lab-0.1.7-m4-ui-20261209/screens/report.json.

Remaining: use a new explicitly authorized owned loopback fixture and an independently signed, enabled Lab when the relevant machine/session is available. Verify true Safari extension-origin storage and hidden-tab receipt plus separate readback. Do not infer current authorization from an old registered extension or replay an uncertain action.
