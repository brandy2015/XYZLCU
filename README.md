# XYZLCU 0.12.2

[简体中文](README.zh-CN.md) · [Changelog](CHANGELOG.md) · [Security](SECURITY.md)

XYZLCU lets a terminal or a Model Context Protocol (MCP) client read and operate one macOS window while you use the mouse in another app. Focus mode uses the selected window's Accessibility controls for background edits, clicks and scrolling. An optional animated border shows which window is selected. Requires macOS 13 or later.

## Install or upgrade

Download the macOS universal ZIP from this repository’s **Releases** page and extract it. Open a terminal in the extracted folder containing `xyzlcu`, `xyzlcu-core` and `install_pair.py`. Installation requires Python 3.

```sh
python3 install_pair.py --from-build .
export PATH="$HOME/.local/bin:$PATH"
xyzlcu --version
```

Version 0.12.2 prints `xyzlcu 0.12.2`. The installer checks both executables and switches them together. To restore the previous complete installation, run `python3 install_pair.py --rollback` from the extracted folder. After an upgrade or rollback, reconnect existing MCP sessions. A running daemon may also need a restart.

To build from source, install the macOS build tools and run `./build.sh --install` from the matching checkout. To try a build in the project directory first, use `./build.sh` and run `./build/xyzlcu`. The source checkout also provides `./build.sh --rollback`.

## Try two windows

The two test documents below were open before the MCP client connected. The real-time capture shows the border moving to the second document and each edit reaching the selected field.

![XYZLCU writes a meeting time in the left document, switches the border to the right document, and updates its task](docs/focus-demo.gif)

Open a blank TextEdit document for this example. The first command lists that app's visible windows. Replace `123` with the ID of your blank document before starting focus. The edit replaces the contents of the selected text area.

```sh
xyzlcu windows --app com.apple.TextEdit
xyzlcu focus start --window-id 123
xyzlcu observe
xyzlcu set-text --role AXTextArea "Meeting at 3 PM"
xyzlcu focus status
xyzlcu focus stop
```

While focus is active, you can switch to another app and keep using your mouse. To move XYZLCU to a second document, run `xyzlcu focus switch --window-id N` before stopping focus. Use a real ID from the window list. A failed switch keeps the previous selection. After switching, run `xyzlcu ax --compact` again if you use numbered control references.

**New in 0.12.2.** Both the CLI and MCP `windows` tool filter by PID, exact app name or bundle ID. `windows` without a filter lists windows across apps. The violet and mint border follows the selected window, clips where other windows cover it and respects Reduce Motion. If the border cannot start, the window stays selected and `focus status` reports `borderStatus` as `unavailable`. Add `--no-border` to `focus start` to disable it.

## Connect an MCP client

Run `xyzlcu mcp-config` and merge the generated `mcpServers` entry into your client's MCP settings. It uses the installed executable's absolute path. Reconnect, then try these tool calls. Replace the example window ID with one returned by `windows`.

| Tool | Arguments | Result |
| --- | --- | --- |
| `windows` | `{"app":"com.apple.TextEdit"}` | Lists the visible windows belonging to TextEdit. |
| `focus` | `{"action":"start","window_id":123}` | Selects the document and starts its border. |
| `focus_status` | `{}` | Reads the current selection and border state. |
| `observe` | `{"snapshot":true}` | Reads the visible controls and returns a comparison token when available. |
| `set_text` | `{"role":"AXTextArea","text":"Meeting at 3 PM"}` | Replaces the text in the selected document. |
| `focus` | `{"action":"stop"}` | Releases the selection. |

Use `{"action":"start"}` with `focus` to select the frontmost app's frontmost normal window, or `{"action":"switch","window_id":456}` to switch to another visible window. For repeated reads, pass the previous token in `observe` as `{"since":"TOKEN"}`. XYZLCU reads the live tree each time and can omit the repeated summary. Some Chrome and Electron apps expose web controls on demand. The focus response reports the result in `webAccessibility` when applicable.

## Permissions

Check the permission from the client that will perform the operation. macOS can attribute access to a terminal, an MCP client or the host that launched a daemon. The `responsibleProcessInfo` field identifies which app to look for in **System Settings → Privacy & Security**.

| Operation | Check in the terminal | MCP `check` arguments |
| --- | --- | --- |
| Inspect controls or edit text | `xyzlcu check --permission accessibility` | `{"permission":"accessibility"}` |
| Capture a window | `xyzlcu check --permission screen-recording` | `{"permission":"screen-recording"}` |
| Listen for input during recording | `xyzlcu check --permission input-monitoring` | `{"permission":"input-monitoring"}` |

Both `check` and bare `request` read the current status. In an unlocked session, run a command such as `xyzlcu request --permission accessibility` to request one missing permission explicitly. In a focused or background session, follow `settingsGuidance` to the appropriate settings pane, then check again from the original client. The selected window stays bound. Some MCP clients separately ask for confirmation before running a tool.

Local builds use ad-hoc signing by default. If you already use a persistent signing identity, set `XYZLCU_CODESIGN_IDENTITY` when building. A change of signing identity, installation layout or host may prompt macOS to reassess existing grants.

## Window capture and compatibility

To capture one document, select it with `xyzlcu lock --pid PID --window-id N`, run `xyzlcu screenshot --out window.png`, then `xyzlcu unlock`. Supply the PID and window ID returned by `windows`. A capture-only lock can use the host's Screen Recording grant even if it reports `axWindow: false`. Screenshots are captured on demand. Set `XYZLCU_PREWARM=1` before starting the daemon to opt in to capture prewarming.

Focus requires a visible window and controls that support the requested Accessibility action. An app can bring itself forward in response to an action. Ordinary locks use Accessibility or process-targeted input. Unlocked global input needs explicit authorization or an explicit target verified as frontmost. `--assert-no-contention` compares pointer and foreground snapshots before and after a command. A process or its windows may still change between observations. See the [security model](SECURITY.md).

The separate practical capture interface requires macOS 14.2 or later, a Screen Recording grant and a binding from a trusted caller. It checks the window owner and frame before and after capture. `capabilities --json`, `identity-observe` and `identity-check` expose process diagnostics. Ordinary focus, input and screenshots use their own interfaces. See the [practical capture contract](docs/IDENTITY_PROOF_PRACTICAL.md).

## Verification and history

Run `./scripts/unit_test.sh` for the deterministic tests. After building, run `./scripts/selftest.sh` for CLI and MCP checks. The following integration checks use temporary test windows. Run them from the host whose permissions you intend to verify.

```sh
python3 -B scripts/identity_integration_test.py build/xyzlcu-core --focus
python3 -B scripts/identity_integration_test.py build/xyzlcu-core --lock-capture
```

Earlier paired measurements used a 144-button window and 16 timed MCP requests per build per case. From 0.12.0 to 0.12.1, median `wait_text` time fell from 5.54 to 1.54 ms for an early label and from 16.64 to 7.53 ms for a late label. To compare two builds on your own system, run `python3 -B scripts/identity_integration_test.py /path/to/older/xyzlcu-core --text-wait-perf build/xyzlcu-core build/text-wait-results.json`. See the [changelog](CHANGELOG.md) and [contribution guide](CONTRIBUTING.md).

XYZLCU is an independent implementation inspired by [LCU](https://github.com/amontlabs/lcu). See the [license](LICENSE).
