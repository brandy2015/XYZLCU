# Independent Agent probe v5 — signed rebuild — 2026-12-14

M4, Apple silicon. Development QA source d9efab7a998cb97b81f7c69972f8271f5bcb8ee3. Rebuilt the updated accessibility-label guide with the exact existing development certificate selected from the verified v4 signature. Strict signature and arm64/x86_64 slices passed; designated requirement text matched v4. No new signing identity, production installation, permission request or authorization change.

Executable SHA-256: 282b978ff8472b74b607962cd1c7f7f22d23172c39d11847498b858e6064e872.

Ran acceptance.py with the locally computed executable hash, --launch-services and --guide-components. Actual result: 15 PASS / 0 SKIP / 0 FAIL. Fourteen checks exercise the newly signed v5 app: pinned universal signature, injected mock policy, passive direct report, ten invalid argument/destination refusals, separate Launch Services report and matching signing identity. One check compiles the current source into offscreen AppKit components with injected policy; it is not a visible UI or signed-app button interaction test.

Direct and Launch Services preflight results differ. This remains an informational observation, not verified TCC attribution or a permission grant. A02 visible UI, actual grants/denials/revocations, A03 full real-interface acceptance, A04 authorized AX/capture, IPC and production release gates remain open. No installed 0.14.3 binaries or live MCP connections were changed.

Local retained build and logs: ~/Developer/XYZLCU-AgentQA-rebuild.cNSkuJ (probe-v5, build.log, acceptance.log, old-dr.txt, new-dr.txt). Build and acceptance commands follow the probe README. See also [previous evidence](AGENT_PROBE_A03_20261214.md).
