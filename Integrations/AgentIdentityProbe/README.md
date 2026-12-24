# XYZLCU Agent identity probe (0.15.0 dev.1)

Isolated, development-signed, passive macOS application identity experiment. Not a replacement for xyzlcu/core, not an IPC server, not an installer or production Agent. No control of other apps, screenshots, background registration or TCC modification. Passive checks never request permission. The separate local permission guide requests Accessibility or Screen Recording only after an explicit button action.

Build in a fresh absolute directory with an existing Apple Development identity:

    XYZLCU_PROBE_SIGN_IDENTITY='<existing identity>' ./build.sh /absolute/new/probe-output

Inspect the direct check:

    "/absolute/new/probe-output/XYZLCU Agent Identity Probe.app/Contents/MacOS/XYZLCUAgentProbe" --check

For a separate Launch Services process, create a fresh private report directory (mode 0700) and launch with:

    open -g -n -a "/absolute/new/probe-output/XYZLCU Agent Identity Probe.app" --args --launch-report /absolute/private/report-directory/identity-report.json

The process exits after writing the report; existing reports are never replaced. Both reports show public Security framework signature information, process metadata and passive preflight booleans. Matching signature identities do not prove identical TCC attribution, or successful real operations. The report deliberately leaves permissionAttributionVerified false. A development signing requirement is not a Developer ID distribution requirement.

2026-12-14 M4, macOS 27.2.1 (26B131), Xcode 27.2 (27B52), Swift 6.4.2 in Swift 6 mode: both architectures and strict signature verified; direct execution reported all three permissions true, Launch Services execution reported all false; signing metadata matched. No permission was requested or granted. First compilation failed because Security APIs require SecStaticCode; fixed with SecCodeCopyStaticCode. Fresh app grant, actual AX/screenshot verification, host upgrade, stable release identity and IPC are still open.

Apple references: https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements/ and https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac/

Do not reuse the probe identity for production until the production signing and migration strategy is decided. Preserve existing installed clients and permission boundaries.

## Development permission guide

Launch the independently signed app with the explicit guide argument (not a production installation):

    open -a "/absolute/new/probe-output/XYZLCU Agent Identity Probe.app" --args --guide

Run the injected-policy self-test without changing system permissions:

    "/absolute/new/probe-output/XYZLCU Agent Identity Probe.app/Contents/MacOS/XYZLCUAgentProbe" --guide-selftest

2026-12-14 M4 v4: Swift 6 universal build, Apple Development signature and policy self-test passed. The self-test uses mock grants and request closures: passive checks do not request access, input monitoring is excluded, denial does not report success, existing grants do not prompt again, revocation is reflected in a fresh snapshot, and a separate screen recording request is allowed. No real permission grant, live GUI appearance check, actual AX mutation or window capture has been verified. The initial Swift 6 build rejected the imported mutable C permission constant; a minimal C bridge resolves that build error without disabling concurrency checking. The bridge is reachable only from the local guide's explicit action. The independent app remains a probe, not the production Agent.

See the repository's todolist.md and codex.md for the remaining acceptance gates.

## Repeatable passive acceptance (A02 / A03, development only)

Use a known development build and its trusted executable hash, not a hash copied
from an unverified download. Run from this folder with macOS, Python 3.9+ and Xcode:

    python3 acceptance.py "/absolute/path/XYZLCU Agent Identity Probe.app" \
      --sha256 <trusted-executable-sha256> --launch-services --guide-components

By default this checks the pinned Mach-O, strict signature, identity and universal
slices, runs the mocked policy self-test and direct passive report, then checks
ten malformed arguments or unsafe destinations inside a disposable directory.
The optional Launch Services check starts a new background accessory instance
with a private, fresh destination. It verifies the report, not just the launch
exit code. Permission differences are informational, never a pass for authorization.
No raw reports or permission details are retained by the harness.

The optional component check compiles the **current source** into a separate
offscreen AppKit test executable using an injected permission policy. It examines
real controls and action wiring, distinct accessibility labels, denial, partial
grants, refresh and revocation. No visible guide or real permission request is
needed. This does not test the signed app's visible layout or VoiceOver narration.
See [M4 evidence and limits](../../docs/validation/AGENT_PROBE_A03_20261214.md).

2026-12-14 v5: freshly signed updated guide, exact v4 designated requirement, 15 passive/component checks passed. Direct vs Launch Services preflight still differs; visible UI and real permission/operation acceptance remain open. [Signed rebuild evidence](../../docs/validation/AGENT_PROBE_V5_20261214.md).
