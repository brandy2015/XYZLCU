# MCP doctor

`xyzlcu doctor --mcp` is a local readiness report. It does not start, switch, or stop focus, and the probe child runs with `XYZLCU_DAEMON=0`.

This command is in the development tree. It is not part of the tagged 0.14.1 release. The checks below were not executed in the Linux authoring environment, which has no Swift toolchain for this Mac package. Run them on a Mac before treating the command as verified.

## Layers

| Layer | What it checks | Failure |
| --- | --- | --- |
| `binary` | The running core, or `.xyzlcu-install/active/xyzlcu-core` when that file is in the same directory. Prints version. Notes an ad-hoc signature when `codesign` reports `Signature=adhoc`. | Exit 1 when the binary cannot be executed or its version probe fails. An ad-hoc, unsigned, or unchecked signature is reported and does not by itself change the exit code. |
| `mcp` | Spawns `xyzlcu-core mcp`, sends `initialize` for `2024-11-05`, `2025-03-26`, and `2025-06-18`, then `ping` and `tools/list`. | Exit 1 when the child does not accept those versions, name the server `xyzlcu`, and return a tool list. A missing ping result stays in the report and does not fail the handshake. |
| `tool` | Calls read-only `focus_status`. | Exit 1 when the call is missing or returns an error. `active: false` is a successful read. |
| `registration` | Reads `~/.codex/config.toml`, `~/.agents/plugins/marketplace.json`, and `~/.codex/plugins/` when they exist. | Missing, disabled, or unreadable registration is `warn`. Exit stays 0 when the three layers above passed. |

The JSON field `sessionTypeDetected` is false. ChatGPT Instant and High chats do not execute local MCP, and that session type is not stored in these files. The report tells the operator to use Codex, local Work, or a Secure MCP Tunnel. The same hint is printed on standard error.

An exact `mcp_servers.xyzlcu` / `mcpServers.xyzlcu` table decides the Codex file. `enabled = false` there remains disabled when another plugin table is enabled. A cache directory named `xyzlcu` without a manifest flag is registered with `enabled: null`.

`XYZLCU_DOCTOR_HOME` must be an absolute directory. It selects only the registration files. A relative value does not fall back to the real home.

## Run on a Mac

```sh
./build.sh
swift test --filter MCPDoctorTests
python3 -B scripts/mcp_doctor_test.py
./build/xyzlcu doctor --mcp
```

`./scripts/unit_test.sh` includes `MCPDoctorTests`. `./scripts/selftest.sh` runs `scripts/mcp_doctor_test.py` after the existing CLI and MCP checks. The Python script uses a temporary home, does not edit the real Codex config, and expects `focus_status` to complete without a focus change.

For an installed copy, run `xyzlcu doctor --mcp` in Terminal on the Mac where the client runs. Exit 1 means the binary or the stdio server failed. Exit 0 with `registration.status` of `warn` means the server answered and the client entry is missing or disabled.

## Main integration — 2026-12-08

On M62 with Xcode 27.2 / Swift 6.4.2, fixed the missing depth argument label and corrected two test fixtures that confused requests (including a notification) with response indices. Full 175-test XCTest run passed; the actual universal core/client pair passed the doctor integration script, including binary, handshake, focus_status, registration, client routing and mcp-config. No registration or focus change. This is unreleased RC5 candidate evidence, not a change to the stable release.
