# XYZLCU 0.15.1-dev.1 — Agent control center, preview modes, compact `#N` contract

Development-only continuation of `dev/0.15.0-agent-identity`. The published 0.15.0 preview tag and assets are unchanged. Stable remains 0.14.1. This Linux cloud environment cannot run AppKit/AX binaries; the evidence below is limited to Foundation policy compilation and unit checks.

## Implemented development scope

- Separately signed menu-bar Agent control center (`com.xyztech.xyzlcu.agent.control`) with session/window/action/result display and Allow / Deny / Take over / Emergency stop / Resume.
- Double-Esc detector and `emergency-stop`. Later dispatch is refused. Already sent actions are not undone or replayed.
- `scripts/local-identity.sh` stable local signing identity helper, analogous to a rebuild-surviving TCC identity. Not a Developer ID.
- `dry-run` / MCP `dry_run`: resolve `#N`, re-check identity, highlight, return the plan, do not mutate.
- `guide` / MCP `guide`: point or circle `#N` with an optional label. Guide refuses press and set_text.
- Observe now publishes structured `elements` with `#N` refs. `act` re-checks role, bounds, pid and window immediately before dispatch, then reads back.
- First-launch bilingual readiness UI backed by passive permission checks and `doctor --mcp` when a core binary is present.

## Linux checks actually run

- Swift 6.1.2 compiled the five new IdentityProof policy files.
- Policy self-test: 22/22 passed (ref parse, re-check, dry-run/guide, double-Esc, control admission, doctor readiness rows).
- `scripts/local-identity.sh` refused on Linux with exit 2, as required.

## macOS verification for the owner

Run on the MacBook Pro from this branch. Do not replace the production install.

```sh
git fetch origin
git checkout cursor/0.15.0-agent-control-center-5b2f
swift test --jobs 4
./build.sh
./scripts/selftest.sh
python3 -B scripts/mcp_doctor_test.py
xyzlcu_core=./build/xyzlcu-core

# Compact contract
XYZLCU_SESSION=qa-preview "$xyzlcu_core" focus start --app com.apple.TextEdit --window-id ACTUAL_ID
XYZLCU_SESSION=qa-preview "$xyzlcu_core" observe --snapshot
XYZLCU_SESSION=qa-preview "$xyzlcu_core" dry-run --ref '#1' --action press
XYZLCU_SESSION=qa-preview "$xyzlcu_core" guide --ref '#1' --label 'Look here' --circle
# Confirm the TextEdit body is unchanged after dry-run and guide.

# Agent app
XYZLCU_AGENT_STABLE=1 ./Integrations/AgentControlCenter/build.sh "$PWD/build/agent-control"
"/Users/$USER/…/XYZLCU Agent.app/Contents/MacOS/XYZLCUAgent" --selftest
open "$PWD/build/agent-control/XYZLCU Agent.app"
# First launch should show bilingual readiness, including doctor --mcp rows.
# Menu: Deny, then confirm a later click-el/act is refused.
# Double-Esc: press Esc twice; later mutations must fail with AGENT_EMERGENCY_STOP.
# Resume from the menu before continuing.

# Signing identity reuse
scripts/local-identity.sh
# Rebuild the Agent app with XYZLCU_AGENT_STABLE=1 and confirm codesign -dr stays the same.
```

Record PASS/SKIP/FAIL, macOS version, and whether Accessibility / Screen Recording survived the rebuild. Do not mark A08/A09 or production Agent acceptance complete from this development PR alone.

## Open gates

Real menu-bar layout, VoiceOver, double-Esc while another app is frontmost, highlight pixels, TCC persistence after stable signing, independent Agent AX/capture, production IPC authentication, and the historical Safari/AX multiline failures remain open.
