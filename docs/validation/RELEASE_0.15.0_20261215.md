# XYZLCU 0.15.0 — opt-in development preview distribution

Published 2026-12-15T03:26:00Z, non-draft pre-release, not GitHub Latest. Stable remains 0.14.1. Owner requested numeric 0.15.0. Source tag v0.15.0 = 6b53ccaa56fc2883edb3df586aed65149ddf9de3, on dev/0.15.0-agent-identity, not merged to main. The abandoned dev.1 preview-specific archive-verifier changes were reverted before this build. No dev.1 release was published.

## Actual distribution verification

- M4 arm64, macOS 27.2.1 (26B131), Xcode 27.2 (27B52), Apple Swift 6.4.2; target macOS 13.
- Exact committed source snapshot: 228 XCTest passed, universal CLI/Core built and strictly ad-hoc signature verified, versions both 0.15.0.
- 110 selftests, 68 structured protocol assertions, MCP doctor, 25 transport checks and installer regression passed. Isolated extracted archive installation and actual version readback passed.
- ZIP 2,301,088 bytes; SHA-256 e4f0e473d1a754a3a1c27f6966850863e028694c9d29d909ebfc0d58aac36e48. Ten malformed archive cases refused. Draft assets matched local bytes and GitHub digests; published assets downloaded again and matched byte-for-byte. Published archive manifest, source, signatures and architectures verified.
- Independent child-process tests (4/4) and Swift 6 target type checks are prior dev.1 evidence for unchanged A06 sources, not new production authentication evidence.

## Scope and remaining gates

Only CLI/Core pair, installer, license, notes and manifest are distributed. Independent Agent, synthetic fixture and Safari Lab are not included. A04/A05 real authorization/revocation, A06 system authentication, A07 production routing, menus/Agent UI, AX/Safari historical failures, minimum OS/Intel execution and notarization remain open. No production installation or permission change occurred. Stable promotion is HOLD.

The earlier main's ancestry verifier intentionally requires all numeric tags to be ancestors. Fetching this development-branch tag while checking that older main will therefore require an explicit integration/review decision; do not disable the ancestry check or silently merge unaccepted features. Continue from the development branch. Future changed release inputs must use a new version/tag.

[Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.15.0) · [Notes](../RELEASE_NOTES_0.15.0.md)

Local evidence: /Users/brandomini/Developer/XYZLCU-0150-distribution.UBfFps (swift-test.log, build.log, selftest.log, transport.log, install.log, distribution/negative.log, draft.json, published.json, stable.json, published-archive.json).
