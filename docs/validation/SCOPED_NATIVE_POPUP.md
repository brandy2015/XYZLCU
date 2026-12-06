# Scoped native popup candidate

Base: 52066446dc4615d864ff70ca929397d4b12905ba. Candidate: 0.12.3-dev.

The old scoped select path only searched a popup's AX subtree and required each item to pass the ordinary window check. In a live Safari web form the open native menu appeared as a temporary sibling in the bound window tree; the old path did not select it.

The candidate uses a narrowly scoped selection route. The exact popup is in the bound window, and the menu is explicitly linked by the accessibility provider or is the sole newly appeared anchored menu in the exact bound window's AXChildren tree. Both menu and item are re-resolved before dispatch. Foreign processes, contradictory normal-window identities, stale or ambiguous menus, disabled items and input contention remain refused. No general sameWindow relaxation or simulated input fallback is added. Readback must equal the requested item. An action with uncertain readback is not retried automatically.

Validation on an Apple silicon Mac with Swift 6.4.2:

- SwiftPM debug core and client built.
- 92/92 IdentityProof tests passed, including six new menu-scope cases.
- Existing focus policy CLI/MCP regression script passed.
- Live Safari native duration selector: exact requested item selected; verified true, 845 ms; independent observe confirmed the new value. No cursor movement or frontmost-app switch. Only the form selection was changed; no form submission.
- The fixture tests exercise the pure ownership/selection rules; other providers, custom web popovers, Intel execution and simultaneous input are not claimed as verified.

Public 0.12.2 remains the latest published release until a separate release is created. This candidate does not request additional macOS permissions.
