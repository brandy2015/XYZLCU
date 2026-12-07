# XYZLCU 0.13.0

[简体中文](README.zh-CN.md) · [User guide](docs/USER_GUIDE.md) · [Release notes](docs/RELEASE_NOTES_0.13.0.md) · [Security](SECURITY.md)

XYZLCU lets a terminal or a Model Context Protocol (MCP) client read and operate one macOS window while you use the mouse in another app. Focus mode uses the selected window's Accessibility controls for background edits, clicks and scrolling. An optional animated border shows which window is selected. Requires macOS 13 or later.

## Try it in an AI chat

For first-time setup, choose your assistant in the [quickstart for Codex, Claude and Cursor](docs/AGENT_QUICKSTART.md).

If XYZLCU is already connected, you can check its status directly in the chat.

> Call XYZLCU’s `focus_status` tool and tell me whether a window is already selected.

## Install or upgrade

On the repository’s **Releases** page, open **v0.13.0 → Assets**. Download both `xyzlcu-v0.13.0-macos-universal.zip` and `SHA256SUMS` into the same folder. The ZIP runs on Apple silicon and Intel. You need Python 3 for installation.

Open Terminal in the folder containing both downloads. Check the ZIP before extracting it.

```sh
shasum -a 256 -c SHA256SUMS
```

Continue when you see `xyzlcu-v0.13.0-macos-universal.zip: OK`. If the check fails, download both files from the same release again.

```sh
unzip xyzlcu-v0.13.0-macos-universal.zip
cd xyzlcu-v0.13.0-macos-universal
python3 install_pair.py --from-build .
export PATH="$HOME/.local/bin:$PATH"
xyzlcu --version
```

The expected output is `xyzlcu 0.13.0`. The installer checks the client and core executables and installs them together. The `export` line applies to this terminal session. To use the short command in future zsh sessions, add that line once to `~/.zshrc`, or use `"$HOME/.local/bin/xyzlcu"` as the command.

Upgrading uses the same installer. To restore the previous complete installation, run `python3 install_pair.py --rollback` from the extracted folder. Reconnect existing MCP sessions after an upgrade or rollback. A running daemon may also need a restart.

To build from source, install the macOS command-line build tools and run `./build.sh --install` from the matching checkout. For a project-local build, use `./build.sh` and run `./build/xyzlcu`. The source checkout also provides `./build.sh --rollback`.

## Try one window in Terminal

1. In TextEdit, create a blank document with **File → New** and leave it as TextEdit’s frontmost document. Switch back to Terminal. These first two commands only read the Accessibility status and list TextEdit’s visible windows.

   ```sh
   xyzlcu check --permission accessibility
   xyzlcu windows --app com.apple.TextEdit
   ```

2. Look for `"accessibility": true`. If it is false, enable Accessibility for the app named in `responsibleProcessInfo` under **System Settings → Privacy & Security → Accessibility**, then repeat the check in the same terminal. Accessibility is the only grant this text example needs.

3. Select TextEdit’s frontmost document and read its controls. For a specific document when several are open, append `--window-id N` to the start command, replacing `N` with the document’s `id` from step 1.

   ```sh
   xyzlcu focus start --app com.apple.TextEdit
   xyzlcu focus status
   xyzlcu observe
   ```

4. Confirm that the selected window is your blank document. The status should report `"active": true` and `"available": true`. The border marks the selected document when available. The next command replaces the text area’s contents. To finish after the read-only trial, skip directly to `xyzlcu focus stop`.

   ```sh
   xyzlcu set-text --role AXTextArea "Meeting at 3 PM"
   xyzlcu focus stop
   ```

The blank document should now contain the example text. Stopping releases the window and removes its border. In this demo, XYZLCU edits two open documents by switching the same focus session between them.

![XYZLCU writes a meeting time in the left document, switches the border to the right document, and updates its task](docs/focus-demo.gif)

While focus is active, you can switch to another app and keep using your mouse. To move XYZLCU to a second document, run `xyzlcu focus switch --window-id N` before stopping focus. Use a real ID from the window list. A failed switch keeps the previous selection. After switching, run `xyzlcu ax --compact` again if you use numbered control references.

**Introduced in 0.12.2.** Both the CLI and MCP `windows` tool filter by PID, exact app name or bundle ID. `windows` without a filter lists windows across apps. The violet and mint border follows the selected window, clips where other windows cover it and respects Reduce Motion. If the border cannot start, the window stays selected and `focus status` reports `borderStatus` as `unavailable`. Add `--no-border` to `focus start` to disable it.

## Connect an MCP client

From the terminal in which `xyzlcu --version` succeeded, run the following command.

```sh
xyzlcu mcp-config
```

This prints the configuration for a local stdio MCP server. For clients that accept `mcpServers` JSON, merge the `xyzlcu` entry into the existing server list. In a client with separate fields, choose **stdio**, name the server `xyzlcu`, copy the generated absolute `command` path and set the single argument to `mcp`. Reconnect the client. Run these tools in that client, using the real window ID from `windows` and a blank TextEdit document for the edit.

| Tool | Arguments | Result |
| --- | --- | --- |
| `check` | `{"permission":"accessibility"}` | Identifies the host for this client and checks its access. |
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

For window selection, everyday commands, and help interpreting errors, see the [user guide](docs/USER_GUIDE.md).

XYZLCU is an independent implementation inspired by [LCU](https://github.com/amontlabs/lcu). See the [license](LICENSE).

### Independent background agents (development candidate)

Use XYZLCU_SESSION=agent-name with the CLI or export an independent MCP configuration with XYZLCU_SESSION=agent-name xyzlcu mcp-config. The default binding remains compatible. Named agents use explicit window-scoped AX operations; different application processes may run concurrently and same-application writes share a transaction gate. See [implementation and validation limits](docs/validation/INDEPENDENT_AGENT_SESSIONS.md).

The 0.13.0-dev.2 candidate adds [exclusive cooperative window ownership](docs/validation/EXCLUSIVE_WINDOW_OWNERSHIP.md): a duplicate window claim is rejected, and normal release or verified stale-record recovery permits a new owner.

The 0.13.0-dev.3 candidate adds private atomic record publication and a [20-client contention integration suite](docs/validation/AGENT_TRANSACTION_STRESS.md).

The 0.13.0-dev.4 candidate adds [queryable scoped async AX receipts](docs/validation/AX_WORKER_RECEIPTS.md), distinguishing dispatch, provider return and independently verified effect.

The 0.13.0-dev.5 candidate adds [worker exit and gate diagnostics](docs/validation/AX_WORKER_EXIT_DIAGNOSTICS.md), with a real disposable-worker interruption test.

The 0.13.0-dev.6 candidate adds [scoped native table rows](docs/validation/SCOPED_TABLE_ROWS.md), including bounded paging, scoped scrolling and verified visible selection.

The 0.13.0-dev.7 candidate adds [scoped custom webpage choices](docs/validation/SCOPED_WEB_CHOICE.md), with real local WKWebView acceptance.

The 0.13.0-dev.8 candidate adds [native slider semantic movement](docs/validation/SCOPED_RANGE_CONTROLS.md) without pointer drag.
