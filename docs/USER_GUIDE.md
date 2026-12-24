# XYZLCU user guide

[简体中文](USER_GUIDE.zh-CN.md) · [Install, verify and try XYZLCU](../README.md) · [Changelog](../CHANGELOG.md) · [Agent Control Center](../Integrations/AgentControlCenter/README.md)

Use **focus mode** to let an assistant edit one document while you use the mouse in another app. To save just a picture of a window, you can use an ordinary window lock with Screen Recording permission. Both workflows start by identifying the window and end by releasing it.

## Connect Codex or another MCP client

For a first session with Codex, Claude or Cursor, follow the setup steps for your app and copy the chat prompts to try them on a blank document. [Agent quickstart](AGENT_QUICKSTART.md)

Install release `v1.1.0` via [Quick Start](../README.md#quick-start). Run `xyzlcu --client-version`, `xyzlcu --version`, and `xyzlcu doctor --mcp`. Both binaries should report `1.1.0` and `doctor --mcp` should report `registration.status: "pass"` once connected. RC9 supports verified native control in its tested scope, not arbitrary Safari text editing; Lab 0.1.10 is not bundled.

**With the Codex CLI installed**, register the local server and inspect its configuration. These commands use the installer's default location. If you installed elsewhere, use the absolute path to your installed `xyzlcu-core`.

```sh
codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp
codex mcp get xyzlcu
```

**For clients that accept JSON**, run `xyzlcu mcp-config` and merge the `xyzlcu` entry under `mcpServers` into the client's existing settings. Keep any other servers. Reconnect the client or open a new session and call `focus_status`. The `active` field tells you whether a focus window is already selected. If another task is using it, let that task finish before selecting a new window.

To separate a broken install from a missing client entry, run `xyzlcu doctor --mcp` on the Mac. Exit 1 means the binary or the MCP handshake failed. Exit 0 with a registration warning means the server answered. ChatGPT Instant and High chats do not execute local MCP; use Codex, local Work, or a Secure MCP Tunnel. See [Check MCP readiness](../README.md#check-mcp-readiness).

| Task | MCP tool | Example arguments |
| --- | --- | --- |
| List TextEdit windows | `windows` | `{"app":"com.apple.TextEdit"}` |
| Select one window | `focus` | `{"action":"start","window_id":123}` using an actual `id` from the list |
| Read controls | `observe` | `{"snapshot":true}` |
| Preview a numbered control | `dry_run` | `{"ref":"#1","action":"press"}` |
| Point at a control without acting | `guide` | `{"ref":"#1","label":"Body","circle":true}` |
| Act on a numbered control and read back | `act` | `{"ref":"#1","action":"press"}` |
| Replace the body of the test document | `set_text` | `{"role":"AXTextArea","text":"Meeting Thursday at 15:00"}` |
| Wait for text to appear | `wait_text` | `{"text":"Meeting Thursday at 15:00","timeout":5}` |
| Release the window | `focus` | `{"action":"stop"}` |

## Select a window and its controls from Terminal

1. Open a blank test document in TextEdit and run `xyzlcu windows --app com.apple.TextEdit`. The `id` field identifies a window. The `pid` identifies its process, which may own several windows. If titles are blank or similar, minimize unrelated windows and check the position and dimensions of the remaining target.
2. Run `xyzlcu focus start --app com.apple.TextEdit --window-id 123`, replacing 123 with the **window ID** you checked. Run `xyzlcu focus status` and verify `app`, `windowId`, and that `active` and `available` are both `true`. The border is a visual cue. Add `--no-border` to the start command if you prefer to hide it.
3. Run `xyzlcu observe` to read the window and `xyzlcu ax --compact --text` to see control roles and names. The compact listing shows short role names. For example, `TextArea` is `AXTextArea` in a command, and `Button` is `AXButton`. If the blank document has one `TextArea`, try the two commands below. The first **replaces the entire field**. The second reports its `value` so you can check the result.

```sh
xyzlcu set-text --role AXTextArea "Meeting Thursday at 15:00"
xyzlcu value --role AXTextArea
```

If several controls share a role, target one by the actual `--title` and `--role` you observed. To use numbered controls from Terminal, start the service with `xyzlcu serve --background`, then run `xyzlcu ax --compact --text`. For example, `xyzlcu value --ref 3` reads control 3 from that listing. References belong to the process that produced them. List controls again after switching windows or after the interface changes. For repeated reads, `xyzlcu observe --snapshot` can return a `snapshot` token. Supply it to `xyzlcu observe --since TOKEN`. The field `unchanged: true` means the newly read summary matches.

To work in another document, use `xyzlcu focus switch --window-id 456` with its actual window ID. A failed switch keeps the previous selection, so check `focus status` before writing again. Finish with `xyzlcu focus stop` and check that the status reports `active: false`. With the default configuration, Terminal and MCP sessions running under the same account share the window binding. Switching or stopping in one session affects the other.

### Find a button or scroll to a control

Within an active focus session, use the control role and title reported by `ax --compact --text`. For example, in an app that exposes a button called “Show Details”, `xyzlcu find --role AXButton --title "Show Details"` locates it. Use `xyzlcu scroll-to --role AXButton --title "Show Details"` to bring it into view, then `xyzlcu press --role AXButton --title "Show Details"` if you intend to open it. Run `observe` again to check whether the details appeared. The corresponding MCP tools are `find`, `scroll_to` and `press`, each taking `{"role":"AXButton","title":"Show Details"}`. Substitute the label from your app.

### Select a native popup (0.12.3 development candidate)

In the candidate build, use the exact popup title and item label observed in the bound window:

```sh
xyzlcu select --popup "Duration" --item "1 year" --timeout 8
```

Native menus that appear as a temporary child of the selected window are supported only when their ownership can be proved. The result must report `verified: true`; reread the control with `observe`. A menu already open without a proven popup relationship, an ambiguous label, a disabled item, a different window or input contention is refused. Close unrelated menus, then observe again. A failed readback after AXPress does not establish that the action had no effect; inspect the current value before retrying. Custom web popovers that are not native AX menus are not covered by this change. This fix is included in 0.13.0.

## Capture one window

For an image of one window, grant Screen Recording to the host performing the capture, then use an ordinary window lock. Inspect `xyzlcu focus status` and `xyzlcu lock --status` first. If another task owns the current window, let that task finish before starting the capture.

Take the `pid` and `id` from the **same row** of `xyzlcu windows --app com.apple.TextEdit` and replace both example numbers below. The `&&` ensures the screenshot runs only after the lock succeeds. Work in a writable directory and choose a fresh filename.

```sh
xyzlcu lock --pid 1234 --window-id 123 && \
  xyzlcu screenshot --out test-window.png
```

Open the PNG to verify the result. A lock reporting `axWindow: false` can still be used for capture through Screen Recording. Run `xyzlcu unlock` to release the ordinary lock when finished or after an error. The corresponding release command for a focus session is `xyzlcu focus stop`. Developers who need before-and-after checks against a caller-supplied window binding can use the [practical capture interface](IDENTITY_PROOF_PRACTICAL.md).

## Resolve permission prompts and other common problems

Run diagnostics in **the client where the operation failed**. macOS may attribute access to Terminal, the desktop MCP client, or the app that launched a background service.

| Symptom | What to do | What to check |
| --- | --- | --- |
| Terminal reports `command not found: xyzlcu` | With the default installation, run `"$HOME/.local/bin/xyzlcu" --version`. If it works, add `export PATH="$HOME/.local/bin:$PATH"` to your shell startup file (such as `~/.zshrc` for zsh). | Open a new terminal and run `xyzlcu --version`. |
| Reading or editing controls fails | Run `xyzlcu check --permission accessibility`, or call MCP `check` with `{"permission":"accessibility"}`. Find the host listed in `responsibleProcessInfo` under System Settings → Privacy & Security → Accessibility. | Check again in the original client. The `accessibility` field should be `true`. |
| Controls work, but screenshots fail | Check `screen-recording` the same way and enable Screen Recording for the reported host. If recording input events reports a missing permission, check `input-monitoring`. | Look for `screenRecording` or `inputMonitoring` in the original client's result. |
| Prompts continue after granting access | Compare the host identities from both checks. With a window already bound, follow `settingsGuidance` in System Settings. A prompt from the MCP client to approve an individual tool call is managed by that client. | Try a read-only `observe` in the same client. If macOS asks you to quit and reopen the host, reconnect and check again. |
| Window absent or `FOCUS_TARGET_UNAVAILABLE` | Restore a minimized window and list it again using `windows --app`. A reopened document may have a new window ID. | Switch to the new ID and verify `windowId` and `available` in `focus status`. |
| `FOCUS_SCOPE_REFUSED` or a button does not respond | Use `observe` to look for a control inside the window. Focus supports accessibility actions offered by the app. Custom controls, dragging, and app-wide menus can require manual interaction. | Check the resulting value or visible state. Some apps bring themselves forward in response to an action. |
| `LOCK_FAILED` after choosing a window | Inspect `focus status` and `lock --status`. After a failed focus start, start again with the correct window or run `focus stop`. After a failed ordinary lock, lock the intended window again or run `unlock`. | Verify the expected state before performing the next action. |
| A numbered reference fails | Run `ax --compact` again in the same Terminal service or MCP connection and use the new number, or select by role and title. | Read the control or check its name before writing. |
| An upgrade still reports an old version | Run `command -v xyzlcu` and `xyzlcu --client-version` to check the installed path and client version. Reconnect MCP. If you use the Terminal service, run `xyzlcu serve --stop` when it is idle, then `xyzlcu serve --background`. | Both client/core versions must match the selected release. Rollback requires a complete prior pair and compatible scheduler metadata; see the README. Do not discard checkpoints to force a downgrade. |

## Disconnect or uninstall

1. Finish your current task and run `xyzlcu focus stop` to release a focus session, or `xyzlcu unlock` for an ordinary lock. Check `xyzlcu serve --status`. If the service is running, stop it with `xyzlcu serve --stop`.
2. If you registered the server with the Codex command above, run `codex mcp remove xyzlcu`. In a JSON-configured client, remove the `xyzlcu` entry under `mcpServers` and disconnect or restart the connection. You can stop here to pause use.
3. To uninstall the default installation, press **⌘⇧G** in Finder and open `~/.local/bin`. Press **⌘⇧.** to show hidden items. Move `xyzlcu`, `xyzlcu-core` and `.xyzlcu-install` to the Trash. The last folder includes the copy used for rollback. If you chose a custom installation directory, use that directory instead. macOS permissions belong to the host. Revoking Terminal or the MCP client's access in System Settings affects other tools running in the same host.

## Report a problem

To report a problem, include the version, the command or tool name, the relevant permission booleans, the error code and the smallest steps that reproduce it. Review window titles, document text, screenshots and account paths before sharing diagnostics. [Reporting issues and contributing](../CONTRIBUTING.md) · [Private security reports](../SECURITY.md)

### Attached native file panels (development candidate 0.12.3-dev.2)

Bind the original document window, open its file picker with the intended upload control, then use the scoped file-panel commands. See [commands and safety limits](validation/SCOPED_FILE_PANEL.md). Confirm only an exact absolute path that was independently read back. A closed native panel does not prove the website saved the file. Explicit strict input checking remains available; the default scoped AX route tolerates only proven unrelated passive activity and still refuses uncertain discrete input.

Local M62 follow-up: proven ColumnView ancestor-chain selection and explicit --open-path PATH are supported. Do not force a disabled confirmation button; native item action closure requires independent acceptance verification. See [M62 validation and limits](validation/M62_FILE_PANEL_FOLLOWUP_20261207.md).

For an attached file panel, --row-select-path PATH explicitly uses the row's writable AXSelected attribute rather than the outline setter. It refuses replacement of a different selected file. --cancel dismisses the proven attached panel. A verified path with selectionState singlePathButConfirmationDisabled is not ready for confirmation; never treat it as a completed upload.

### Independent named agents (0.13.0-dev.1)

Use a unique XYZLCU_SESSION per agent, select the exact numeric window ID, and export its MCP configuration with mcp-config. Named agents are background AX-only; they never silently use key events or a shared clipboard. See [named session usage and concurrency limits](validation/INDEPENDENT_AGENT_SESSIONS.md).

In 0.13.0-dev.2, a document window may be owned by only one current-version focus session. A WINDOW_ALREADY_RESERVED error is not an instruction to retry or take over; wait for its owner to explicitly release or select another window. See [window reservation lifecycle](validation/EXCLUSIVE_WINDOW_OWNERSHIP.md).

Typed busy errors SESSION_TRANSACTION_BUSY and APP_TRANSACTION_BUSY mean the transaction gate was not acquired; no mutation was dispatched by that request. Do not blindly retry any other error, uncertain action, or ownership conflict. See [stress acceptance](validation/AGENT_TRANSACTION_STRESS.md).

Use worker-status TASK_UUID or MCP worker_status to inspect the latest scoped asynchronous receipt. A provider return is not business verification. See [receipt lifecycle and limitations](validation/AX_WORKER_RECEIPTS.md).

worker-status also reports worker birth identity, advisory receipt age and separate nonblocking gate probes. These diagnostics do not prove responsiveness, provider cancellation or authorization to act. See [exit diagnostics](validation/AX_WORKER_EXIT_DIAGNOSTICS.md).

Use table-rows or MCP table_rows for a proven native table AXIdentifier. Inspect, scroll, and select are separate operations. Selection requires a provider-visible zero-based index and exact first-cell text; see [scope and limits](validation/SCOPED_TABLE_ROWS.md).

Use web-choice / MCP web_choice only for an already-open exact labelled group and a separate button with a verifiable old/new title. See [contract and limits](validation/SCOPED_WEB_CHOICE.md).

Use range-control / MCP range_control for native AXSlider inspection and exact numeric value changes. This is not general drag-and-drop. See [scope and validation](validation/SCOPED_RANGE_CONTROLS.md).
