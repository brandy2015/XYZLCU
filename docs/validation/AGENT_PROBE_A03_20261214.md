# Independent Agent probe • M4 • 2026-12-14

Development only. A02 and A03 remain open. The original installed client was not changed.

- Host: Apple silicon M4, macOS 27.2.1 (26B131), Swift 6.4.2 in Swift 6 mode,
  Python 3.9.6. Isolated branch based on 542d15bd52e6dbd734ed6c2debc5f4a5ebbf8161.
- Harness and updated guide controls: c7a1079f60c5e5b1354438dd333cade3e7ff968d.
  [Instructions](../../Integrations/AgentIdentityProbe/README.md#repeatable-passive-acceptance-a02--a03-development-only).
- Existing v4 Apple Development app, version 0.15.0 dev.1, executable SHA-256
  3a7258356b35fb3ff27038a17a254f8b4740f7f4c5ab71f42d844a69a548943a.
  The signed app predates the accessibility-label changes. The harness does not
  sign, install or replace it.
- Full run with both optional flags: **15 PASS / 0 SKIP / 0 FAIL**. The original
  signed app supplied 14 checks: universal arm64 + x86_64 and strict signature,
  injected policy self-test, passive direct report, ten invalid argument and
  destination refusals (exit 2), and a separate passive Launch Services report.
  Code identity matched; preflight results differed. No attribution was inferred.
  Separately, an intentionally incorrect digest failed before execution (exit 1).
- The fifteenth check compiled the new source's AppKit controls without showing
  a window, injecting mock permissions and exercising the actual button targets.
  Different names identify Accessibility vs Screen Recording even though their
  visual button titles match. A fresh snapshot changed the enabled states and
  accessible status text after denial, partial grants, and revocation. Input
  Monitoring had no request control. A first test attempted to change AppKit's
  activation policy and failed; the final harness only checks that the test host
  is not a regular foreground application. No system permissions were requested.
- The updated production entry point and guide passed separate Swift 6 type
  checks targeting macOS 13 arm64 and x86_64. This is not Intel runtime evidence.
- Pending: verify a freshly signed build of these sources, live VoiceOver and
  keyboard navigation, visible layout and contrast, actual independent grants,
  denial and revocation, real AX/capture and production integration. These
  results do not close any release, TCC or IPC gate.
