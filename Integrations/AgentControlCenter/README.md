# XYZLCU Agent Control Center (0.15.1-dev.1, menu updated in 0.15.3-dev.1)

Separately signed development menu-bar app. Not the published 0.15.0 CLI preview, not the identity probe, and not a production Agent. Bundle ID `com.xyztech.xyzlcu.agent.control` is a development identity; A01 production ID remains open.

The app shows the current session, target window, last action and result from the private `~/.xyzlcu/agent-control.json` record. Menu commands: Allow next, Deny, Take over, Emergency stop, Resume. Double-Esc also requests emergency stop. Already dispatched actions are not undone.

0.15.3-dev.1 adds a compact safety section: Guide read-only toggle (`guide-mode` / `XYZLCU_MODE=guide`), session-scope clipboard guard, takeover / loop-breaker status with one-click reset, and live latency p50/p95 from `~/.xyzlcu/latency.jsonl`. Header status pills keep the redesigned non-truncating layout.

First launch opens a bilingual readiness window backed by passive permission checks and `xyzlcu doctor --mcp` when a core binary is found. Permission buttons request Accessibility or Screen Recording only after an explicit click. Input Monitoring is not requested.

## Stable local signing

```sh
XYZLCU_AGENT_STABLE=1 ./build.sh /absolute/new/agent-output
open "/absolute/new/agent-output/XYZLCU Agent.app"
```

Or pass an existing identity:

```sh
XYZLCU_AGENT_SIGN_IDENTITY='<existing identity>' ./build.sh /absolute/new/agent-output
```

`scripts/local-identity.sh` creates a self-signed identity in its own keychain so TCC grants can survive rebuilds. It is not a Developer ID. Switching from ad-hoc signing needs one last grant.

## Self-test (no GUI)

```sh
"/absolute/new/agent-output/XYZLCU Agent.app/Contents/MacOS/XYZLCUAgent" --selftest
```

This development app does not open an unauthenticated control port, does not install a login item, and does not replace the production CLI pair.
