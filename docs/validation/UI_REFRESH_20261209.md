# XYZLCU visual refresh — RC8 / Safari Lab 0.1.5

2026-12-09, M6-2. UI-only candidate based on main 0f28170. Core/client 0.14.2-rc.8 and independent Lab manifest 0.1.5/native 1.1.5. This is not a new stable release, installed upgrade or Safari lifecycle repair. Stable 0.14.1 and published RC7 remain unchanged.

## Changes / 界面变化

- **Native focus border:** layered neutral outline, violet track, moving violet ribbon and cyan highlight; four-second lap. Respect system reduced-motion and increased-contrast settings, backing scale and rounded window geometry. Keep clipping to exposed rectangles, nonactivating panel, mouse passthrough, exact session identity and window ordering unchanged. No overlay labels that obscure target content.
- **Safari popup:** cohesive light/dark palette, compact 368pt layout with a responsive 320pt breakpoint, existing brand image, separate connection/document/receipt summaries, primary bind action and distinct diagnostic controls. Exact existing five command labels, IDs, runtime message kinds and full JSON response preserved. Scrollable selectable raw JSON, visible focus styles and high-contrast/reduced-motion CSS. In-flight action lock, ten-second UI timeout, uncertain-outcome feedback, no automatic retry. A port object, recorded binding or a prior receipt is not proof of current authorization or persistence.
- **Host:** checked-in local HTML/CSS/JS replace the generated placeholder; bilingual English/Simplified Chinese controls and explanatory text, adaptive light/dark cards, state refresh, explicit open-settings action and setup guidance. Existing WKWebView/Storyboard/AppKit architecture preserved, no remote resource. View controller validates exact local main-frame bridge, limits concurrent queries, bounds UI wait, and ignores stale generation results after cancellation or timeout. UI version and enabled/disabled/unknown state are distinct; settings callback does not imply permission.
- **Scope:** only UI presentation/host status controls and core version-sensitive files changed. Background routing/content protocol, native command dispatch, browser permissions, URL scope, scheduler, paired installer and macOS 13 deployment target unchanged. No automatic rebind/replay. No production webpage, XYZShare, installed binary or global permission changed.

## Actual visual evidence

These are actual screenshots of the **packaged local resources in an owned WKWebView test fixture**, with synthetic native response data. They are not screenshots of a production or newly installed Safari extension.

| View | Screenshot |
| --- | --- |
| Host, 680pt light | [host-light.png](ui/20261209/host-light.png) |
| Host, 390pt dark / Chinese | [host-dark-narrow.png](ui/20261209/host-dark-narrow.png) |
| Popup, 368pt light | [popup-light.png](ui/20261209/popup-light.png) |
| Popup, 320pt dark | [popup-dark-narrow.png](ui/20261209/popup-dark-narrow.png) |

## Actual validation / 实测

| Check | Result |
| --- | --- |
| Core isolated SwiftPM XCTest | 181/181 |
| Core Release universal build | arm64 + x86_64 for both executables; version RC8, strict ad-hoc signatures verified |
| Native focus fixture against the RC8 Release binary | 20/20, no skips |
| Border pixel capture | 2536 colored edge pixels; 1713 changed edge pixels; zero opaque interior pixels; actual reduced-motion setting false |
| Window move/resize/hide/switch, read/write scope, foreground and pointer | PASS within owned fixture |
| Core selftest / protocol | 110/110 including 13 screenshot checks; 68 structured assertions; MCP doctor passed |
| Transport/command/batch | 25/25 |
| Lab final unsigned Xcode build | PASS; Swift 6 language mode, macOS 13; manifest 0.1.5/native 1.1.5 |
| Exact packaged UI resource comparison | PASS |
| Actual WKWebView interface fixture | 64/64 across four configurations; [machine-readable report](ui/20261209/report.json) |
| Existing mock native routing | 31/31 |
| Existing owned hidden WebKit protocol fixture | 32/32 and independent DOM report |
| Native state-policy fixture | 8/8 |
| Synthetic two-page fixture gate selftest | PASS, not new live Safari evidence |

A prior iteration failed the compact viewport check at 320pt dark; adjusted small-screen spacing and raw-response height, rebuilt the complete Lab, then all 64 checks passed. A first transport invocation omitted the C-client argument and failed before tests; the corrected invocation passed all 25. The actual four screenshots were visually reviewed after the final rebuild.

Native focus geometry and motion are verified under current machine settings; high-contrast and reduce-motion UI paths are implemented but system setting changes were not performed. Lab host HTML and popup are rendered in actual WebKit with test-only bridge responses. The final Lab build is unsigned; actual Safari registration, accessibility-tree control behavior with new layout, native host settings presentation and real 0.1.5 message delivery have not been verified. No Intel hardware or notarization validation. The existing 0.1.4 hidden-tab receipt/lifecycle failure and RC7 native AX multiline failure remain open; UI summaries clarify rather than repair those limitations.

## Reproduce

From an isolated checkout on a Mac with Xcode:

    swift test
    ./build.sh
    python3 -B scripts/identity_integration_test.py "$PWD/build/xyzlcu-core" --focus
    bash scripts/selftest.sh "$PWD/build/xyzlcu-core"
    python3 -B scripts/transport_deadline_test.py "$PWD/build/xyzlcu-core" "$PWD/build/xyzlcu"
    node Integrations/SafariWebEngine/Tests/background-routing.test.cjs
    python3 -B Integrations/SafariWebEngine/Tests/run-webkit-fixture.py
    python3 -B Integrations/SafariWebEngine/Tests/live-pair-fixture.py --selftest

For the packaged UI fixture, choose a new private build directory and use the existing unsigned build script:

    L="$PWD/Integrations/SafariWebEngine"
    QA="$(mktemp -d)"
    "$L/build-lab.sh" "$QA/lab"
    A="$QA/lab/DerivedData/Build/Products/Debug/XYZLCUWebLab.app"
    mkdir "$QA/screens"
    swiftc -swift-version 6 -parse-as-library "$L/Tests/WebInterfaceFixture.swift" -framework AppKit -framework WebKit -o "$QA/ui-fixture"
    "$QA/ui-fixture" "$QA/screens" "$A/Contents/Resources/Base.lproj/Main.html" "$A/Contents/PlugIns/XYZLCUWebLab Extension.appex/Contents/Resources/popup.html"

These commands do not install an upgrade. Use the existing required GUI permissions, not permission changes. This review is on Apple silicon (Xcode 27.2, Swift compiler 6.4.2, macOS 27.2.1). The minimum system baseline is unchanged.

Evidence directory (temporary, M6-2): /tmp/XYZLCU-UI-20261209.X0rOaf. Core and UI artifacts were isolated. The signed stable release and the previously validated 0.1.4 Lab are not replaced.
