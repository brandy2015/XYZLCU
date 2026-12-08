# Use Codex, Claude or Cursor with one Mac window

[简体中文](AGENT_QUICKSTART.zh-CN.md) · [Install XYZLCU](../README.md#install-or-upgrade) · [Full user guide](USER_GUIDE.md)

## Try one message in chat

> Call the XYZLCU `focus_status` tool now. Just tell me whether a window is currently selected.

Look for an actual tool call. Either “no window selected” or “a focus session is active” means the connection works. Go straight to the blank-document exercise. If your assistant cannot find the tool, follow [first-time setup](#first-time-setup). This check only reads status.

## Let the assistant edit a test document

Open TextEdit on the Mac and create a **blank document**. You can save it as `XYZLCU-test` to distinguish it from other documents. Paste the following message into your assistant. You can switch to another app and keep using your mouse.

> Use XYZLCU to edit only my new blank TextEdit test document. First check whether another task already has a window selected. Pick my document from the visible TextEdit windows. If the choice is unclear, let me choose. Once you have confirmed that the body is empty, replace it with “Meeting Thursday at 15:00”. Read it back to me, then end the focus session you started. Keep my mouse pointer in place.

**What success looks like.** The document displays “Meeting Thursday at 15:00”, the assistant reads back that text, and it reports that it released the window. When available, a border marks the target until the session ends. For a read-only trial, ask “Tell me whether the body of the test document is empty, then end your focus session.”

For everyday tasks, try “Read the field labeled Status in this window”, “Switch to my second test document and confirm the target before continuing”, or “End the focus session you started”. If the target has closed or the control does not support a background action, select the window again or complete that step manually.

## First-time setup

Install XYZLCU on **the Mac whose windows you want to control** and use a locally running agent client. For the default installation, run this line in Terminal. Its output includes the absolute `command` path for your Mac.

```sh
"$HOME/.local/bin/xyzlcu" mcp-config
```

If the file is missing, follow the [installation and version check](../README.md#install-or-upgrade). For a custom installation, run `xyzlcu mcp-config` in the terminal where XYZLCU works. Choose the row for your client.

| Your client | One-time setup |
| --- | --- |
| **Codex desktop** | Open **Settings → MCP servers → Add server**, name it `xyzlcu` and choose `STDIO`. Paste the generated `command` path into the command field. Enter `mcp` as a single, separate argument. Save and use the restart action shown in settings. |
| **Codex CLI** | For the default installation, run `codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp` in Terminal. Start a new local Codex session. Desktop and CLI share configuration on the same Codex host, so you only need to register it once. [Codex MCP setup](https://developers.openai.com/codex/mcp/) |
| **Claude Code CLI** | In the project directory, run `claude mcp add --transport stdio xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp`. The default scope is private to you in that project. Start local Claude Code and enter `/mcp` to inspect the connection. [Claude Code MCP setup](https://code.claude.com/docs/en/mcp) |
| **Claude Desktop** | Open **Settings → Developer → Edit Config**, or press **⌘⇧G** in Finder, open `~/Library/Application Support/Claude`, and edit or create `claude_desktop_config.json`. Add the configuration as described below. Fully quit with **⌘Q** and reopen Claude. [Claude Desktop local setup](https://modelcontextprotocol.io/docs/develop/connect-local-servers) |
| **Cursor** | Edit or create the user configuration file `~/.cursor/mcp.json`. Add the configuration as described below, enable `xyzlcu` in the MCP tool settings and open Agent chat in a local project. [Cursor MCP setup](https://cursor.com/docs/mcp) |

**Adding JSON in Claude Desktop or Cursor.** Paste the full command output into a new empty file. For an existing configuration, merge just the `xyzlcu` entry under `mcpServers` and keep the other servers. Use the actual path from the output. Once saved and reconnected, try the first chat message again.

## If you get stuck

| What happened | What to do |
| --- | --- |
| The agent describes the feature without calling it | Ask “Call XYZLCU's `focus_status` now and report the result.” If `xyzlcu` is missing from its tools, check the executable path and separate `mcp` argument, then reconnect the local session. On the Mac, run `xyzlcu doctor --mcp`. Exit 1 means the binary or handshake failed. Exit 0 with a registration warning means the server answered and the client entry is missing or disabled. |
| The assistant never shows an xyzlcu tool | Run `xyzlcu doctor --mcp` and read `registration`. ChatGPT Instant and High chats do not execute local MCP. Use Codex, local Work, or a Secure MCP Tunnel. |
| The tool connects, but reading or editing a window needs permission | In **the chat that failed**, ask “Use XYZLCU's `check` tool for `accessibility` only. Which app needs access?” Enable the named host under **System Settings → Privacy & Security → Accessibility** and recheck in that chat. This text exercise needs only Accessibility. |
| A confirmation appears before each tool call | Look at which app owns the prompt. The agent client manages per-call approvals. Use the permission check above to inspect macOS access separately. |
| Another task has a window bound, or several documents look alike | Leave the other task's target in place or tell the assistant which document you intend to continue in. List windows again after reopening a document. |
| The border is missing | Ask for `focus_status`. If `available` is `true` and the window ID matches, you can continue. If it is `false`, restore or reselect the window. |

To give this workflow to another agent, point it to the repository's [window-control instructions](../AGENTS.md).

For multiple concurrent agents, use a distinct XYZLCU_SESSION for each client and generate its MCP configuration with XYZLCU_SESSION=agent-name xyzlcu mcp-config. Explicitly bind each intended window; the default session stays independent. See [session details](validation/INDEPENDENT_AGENT_SESSIONS.md).
