# M4 scoped AXPress capability evidence — 2026-12-09

Local branch `codex/m4-ax-verification-20261209`, base commit `68580c3e83a993e03b97dc66fe829607ddc7e8b9` (unpublished RC8 core, Lab 0.1.7/native 1.1.7). Installed core/client remain 0.14.2-rc.7; no installation, tag, stable promotion or permission expansion.

## Defect and correction

The earlier M4 named focus search found the Safari toolbar's XYZLCU Lab button, but attempting the explicitly scoped press was refused before dispatch: No enabled AXPress action is exposed. The previous axActions convenience collapsed provider errors and successful empty/missing action lists. Existing candidate rows also defaulted unknown enabled metadata to true.

Add independent action and enabled-state classifications retaining actual AXError status, bounded action lists, explicit unavailable/malformed state, and canAttemptPress only for successful advertised AXPress and confirmed enabled state. Scoped press --list adds pressCapability while preserving legacy fields and candidate ordinals. The additive evidence is point-in-time and authoritative for interpreting this capability sample; the legacy enabled field remains for compatibility. Named synchronous and asynchronous requests require the stricter fresh capability evidence and the original selected window; named workers independently recheck it before invocation. Missing enabled proof now refuses a named press, even when the role suggests interactivity. This is an intentional conservative compatibility change, not a newly granted input path. Existing non-named dispatch rules, global input restrictions and receipt semantics are not relaxed. A successful capability sample cannot prove subsequent action effect.

## Actual live Safari read-only diagnostic

Using the local Debug core with a distinct temporary named session bound to the exact existing owned QA window, list returned one AXButton named XYZLCU Lab. AX action-name lookup succeeded (AXError 0) and AXEnabled lookup succeeded (true, AXError 0). The advertised actions were toolbar customization actions, with labels 移到上一项, 移到下一项, 从工具栏移除. No AXPress was advertised. The new capability object reported actionState=notAdvertised, enabledState=enabled, canAttemptPress=false. Foreground ChatGPT and real pointer remained unchanged; no contention. The inspection did not invoke any action and its temporary reservation was removed.

This is a positive diagnosis of the missing advertised AXPress in this specific observed background Safari toolbar instance, not a general claim about all Safari versions, modes or buttons. Do not dispatch customization actions as substitutes, bypass a refused action, or represent this diagnostic as a Safari compatibility fix.

## Actual tests

| Test | Result |
| --- | --- |
| SwiftPM XCTest | 192/192 (5 new capability tests) |
| Debug named press capability native fixture | 9/9 |
| Debug bounded press search | 8/8 |
| Debug bounded deep search | 9/9 |
| arm64 Release build | Passed (37.91 s) |
| Release core selftest | 110/110; 13 screenshot checks |
| Release named press capability native fixture | 9/9 |

The actual owned AppKit fixture independently observes enabled and disabled buttons. Listing preserves ordinal and has no effect. Disabled sync/async requests refuse before worker creation or global events; enabled sync/async each produce one counted action, without foreground activation. Pure tests distinguish missing action, provider failure, disabled/unknown and malformed data.

## Safari Lab registration and current live blocker

Separate from the core change, M4 Lab 0.1.7/native 1.1.7 was built with existing Apple Development signing. First build used the wrong certificate display-name suffix as the team ID and failed with code 65. Public certificate OU inspection identified the correct existing team; the corrected build succeeded and strict deep signature verification passed for host and extension, both with Hardened Runtime. pluginkit returned one registered extension. Safari official API initially read enabled=false, and after explicit user enablement read enabled=true (one attempt).

Two independent owned loopback fixture servers were opened in Safari. Both expired at the existing 480-second limit without text mutation: last recorded target page initial=true, input=0, change=0. No confirmed live document binding JSON or full hidden-tab receipt/verification was acquired. The AXPress refusal prevented automated popup access in named background mode. No action replay, alternative input fallback, production policy update, permission modification or live webpage text write occurred. The signed Lab remains a separate development build, restricted to explicitly authorized loopback fixtures.

## Reproduction and evidence

```sh
swift test --jobs 4
swift build -c release --jobs 4
CORE="$(swift build --show-bin-path)/xyzlcu-core"
python3 scripts/identity_integration_test.py "$CORE" --press-capability
python3 scripts/identity_integration_test.py "$CORE" --bounded-press-search
python3 scripts/identity_integration_test.py "$CORE" --bounded-deep-search
```

Local ignored evidence: build/m4-ax-press-capability-swift-test-20261209.log, build/m4-ax-press-capability-release-20261209.log, build/m4-ax-press-capability-selftest-20261209.json, build/m4-{press-capability,bounded-press-search,bounded-deep-search,release-press-capability}-20261209.{log,json}, build/m4-safari-toolbar-capability-readonly-20261209.json. Registration build evidence: build/m4-safari-lab-signed-0.1.7.log (failed) and build/m4-safari-lab-signed-team-0.1.7.log (passed). Owned fixture evidence in build/m4-safari-live-pair-0.1.7-20261209{,-run2}. These are local observations and development artifacts, not release or live production acceptance.
