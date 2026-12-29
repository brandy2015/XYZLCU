# Use Codex, Claude or Cursor with one Mac window

[简体中文](AGENT_QUICKSTART.zh-CN.md) · [Install XYZLCU](../README.md#quick-start) · [Full user guide](USER_GUIDE.md)

> Local RC5 (49, unpublished) can wait for web text in a bound window and press a reviewed button once. Capture preflight and a real window probe have separate results. [MCP examples](validation/SAFARI_WEB_RC5_20261229.md)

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

If the file is missing, follow the [installation and version check](../README.md#quick-start). For a custom installation, run `xyzlcu mcp-config` in the terminal where XYZLCU works. Choose the row for your client.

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

## Codex tasks in XYZLCU

Download the [RC2 universal ZIP](https://github.com/brandy2015/XYZLCU/releases/download/v2.0.0-rc.2/xyzlcu-v2.0.0-rc.2-macos-universal.zip) and [SHA256SUMS](https://github.com/brandy2015/XYZLCU/releases/download/v2.0.0-rc.2/SHA256SUMS). Verify them with `shasum -a 256 -c SHA256SUMS`. Move **XYZLCU.app** to Applications and open it from Spotlight. The app has its own task helper. The CLI and MCP pair are optional. Save drafts and quit older apps before switching. [Release notes](release-notes/v2.0.0-rc.2.md) · [Validation](validation/XYZLCU_UNIFIED_20261227.md).

For a local build only, go to the repository root and build the universal core and the app-only archive. The script refuses an existing output directory. You can pass a fresh absolute path as the first argument.

```sh
XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_xyzlcu.sh
```

The archive `build/XYZLCU-2.0.0-rc.2/XYZLCU-2.0.0-rc.2.zip` contains one **XYZLCU.app**. Before replacing a local install, save work, quit both versions and archive the original. The build is ad-hoc signed and unnotarized. Permissions can differ. Keep one copy in Applications.

Choose **XYZLCU → Codex Tasks**. **Codex** uses the signed-in Codex CLI bundled with ChatGPT for Mac. Requests may use the network. Switch to **Quick Actions** to work offline.

**Use the panel button.** Click **One phrase** next to the hint in a blank draft or Practice. Wait for 1:30, then type or dictate “Reset, then add one three times, run it now” in Practice. Click the red button to stop. Click the progress text to see the counter. This leaves both launch preferences as they were. [Steps and checks](validation/CODEX_PANEL_PHRASE_20261227.md).

<img src="assets/codex-phrase-button-en.png" width="500" alt="One phrase button on the empty Practice panel" />

**Ask once and watch progress.** Choose **Practice** and leave the request blank. In the menu bar choose **One phrase with floating progress**. When the countdown appears, dictate or type “Reset, then add three times, run it now”. No Return is needed. Stop with the red button in floating progress or the menu. Click the progress label to see how far the counter got. The choice expires after 90 seconds or if the request loses focus before submission. Both launch preferences stay unchanged. [Scope and verification](validation/CODEX_ONE_PHRASE_20261227.md).

**Allow more time to stop.** Turn on **Preview each button for 1 second longer** in **Task Settings** before submitting the Practice example. If Codex plans a reset and three increments, click **Stop** while step 3 of 4 is being previewed. Open the task and check for two completed steps and a counter of 1. This setting lasts until quit and applies to future button requests. It leaves the original 20-second approval limit in place. [Timing and checks](validation/CODEX_BUTTON_PREVIEW_20261227.md)

<img src="assets/codex-button-preview-en.png" width="376" alt="Step preview at 3/4 with the Stop button." />
<img src="assets/codex-button-stopped-en.png" width="376" alt="The stopped job retains two completed steps." />

**Use text from a screenshot.** In an empty **Write a draft** task, click the paperclip and choose a local PNG up to 8 MiB. Recognition uses Apple Vision on your Mac. Correct names and dates and delete private lines before clicking **Preview**. This keeps an unsaved copy of the text here. To send the reviewed text and your instruction to Codex, type “Turn this into a checklist for the review” and press Return. Alternatively, press ⌘D and dictate the instruction ending in “run it now”. The image stays local. [Limits and checks](validation/CODEX_IMAGE_TEXT_20261227.md).

<img src="assets/codex-image-en.png" width="518" alt="An editable review of three lines read from a local PNG. Cancel and Preview are available." />

**Keep a draft open while starting another.** With the writing panel active, use ⌘O in a blank draft for one local text file or PNG. Once the text is on screen, ⌘N keeps that version history and your unsent instruction in memory. Switch back using the numbered document menu. Use ⌘S to save the visible version to a new path. Cancelling the dialog keeps the unsaved draft. None of these keys submit a task. [Checks](validation/CODEX_DRAFT_KEYS_20261227.md)

**Resume with a note.** With **Write in steps**, pause the first item in the floating window. Wait until it shows Paused and click the progress text. Press **⌘D** beside the note. Dictate or type “Two lines each, resume now.” Keep a comma or space before the cue. While the two seconds count down, ⌘D cancels the countdown and keeps the note. Esc stops the entire task. Without the cue, press Return to continue manually. The 90-second window closes when the panel loses focus. [Checks and scope](validation/CODEX_SPOKEN_GUIDANCE_20261227.md)

The mini-window notice means the task will return to the previous floating position. Press Return to resume in the full panel. Reopening from the menu bar also keeps the full view. [Checks](validation/CODEX_GUIDANCE_RETURN_20261227.md).

<img src="assets/codex-return-note-en.png" width="588" alt="After the first item, two seconds to cancel before returning to the mini window." />

<img src="assets/codex-resumed-en.png" width="376" alt="The second item is in progress with Pause and Stop available." />

**Review after reopening.** Check the target, plan and remaining time before pressing Confirm in the newly expanded panel. The app keeps the original review deadline. Stop is available throughout the active task. A previously shown Pause or Resume button cannot affect a later step. [Panel tests](validation/CODEX_PANEL_ACTIONS_20261227.md).

**Stop from the menu bar.** Choose Stop next to the active progress. Reopen the menu to stop a different task, even if it has the same title. A pause request lets the current writing step finish. Once the panel is waiting for your guidance the running clock excludes that wait. The input countdown still runs. Stop prevents further steps, and completed work stays visible. An external action already sent may still finish. [Stop and time checks](validation/CODEX_STOP_AND_TIME_20261227.md).

**Bring back just the progress strip.** Close a live strip with × or collapse the active task panel. Choose **Show floating progress** in the XYZLCU menu. The last position is reused when the original display and work area still match. Choose the summary for the full panel or **Stop current task** to prevent later steps. Restoring the strip never approves a plan or extends its deadline. [Tests and limits](validation/CODEX_RESTORE_PROGRESS_20261227.md).

**Check before speaking.** While a cue is active, “don't run it now” and “do not resume now” stay in the editor. You can correct the request and use the cue once. These are limited checks for common endings. Use Esc to cancel a new request or ⌘D to disarm a paused note without ending the task. On an external review, match the app name and the separate number with the window you selected. A long title may be shortened in the middle. Stop if the target is unclear. [Local checks](validation/CODEX_REVIEW_AND_CUE_20261227.md)

**Keep an external task in view.** Select a known test window with ⌘K, click the waveform and include the native button’s exact name in a request like “Press the Add button twice, run it now”. Check the target and steps. Check **Float after approval** to use the compact strip, then **Confirm plan** to begin. Requires existing Accessibility access for this app. [What was tested](validation/CODEX_APPROVAL_PROGRESS_20261227.md).

**Add a note from the progress strip.** In **Write in steps**, pause while Codex writes the first item. Wait for **Paused**, then click the waveform to open the empty note. Try “Keep the checklist to two lines, resume now”. During the two-second delay, ⌘D leaves the task paused. Clicking the text opens details without enabling a cue. [See the checks](validation/CODEX_PROGRESS_STEPS_20261227.md).

**Work from the whole text.** Read the current draft, clear any text selection and leave the request empty. If you want Codex to plan and write separately, check **Write in steps** first. Click **Ask about full text**, then say or type “Make two to-dos in date order, run it now”. During the two-second countdown press Esc to keep the text without sending. The cue starts a task and opens floating progress. The ordinary waveform and manual Return stay in the main panel. Step mode may send the full text, request and prior results in up to four requests. [Scope and example](validation/CODEX_FULL_PHRASE_20261227.md).

**Combine notes before asking Codex.** Use **⌘O** to open the [Friday note](assets/codex-red-maple.txt). Press **⌘N**, then **⌘O** and open the [Wednesday note](assets/codex-green-pine.txt). Click the numbered draft menu and choose **Combine drafts**. Check both rows, read the preview and click **Create draft**. All choices start clear. Only the checked versions become a new local text in number order, up to 24 KiB including the dividers. Press **⌘D** in the new draft and say or type “Make two to-dos, earliest day first. Keep the Chinese team names and weekdays, run it now”. This sends the full new text with the instruction. Use the compact button to watch progress or stop. [Screens and evidence](validation/CODEX_DRAFT_COLLECTION_20261227.md).

**Ask about selection.** Open the [three-paragraph sample](assets/codex-passage-sample.txt) in a blank draft and select the middle paragraph in the XYZLCU panel. Click the waveform by the selection or press **⇧⌘D** while the body has focus. Check that the preview contains just the passage. Use the ending shown on screen after a request, by typing or with macOS Dictation. Esc cancels during the two-second countdown. Return submits manually in the full panel. [See the controls and scope](validation/CODEX_EXCERPT_VOICE_20261227.md). Highlighting alone still submits the full displayed version.

**Return the revision to the original.** After a passage rewrite, open **Compare to original**. Check the document number, version and highlighted occurrence. **Create version** returns you to the original draft with one new version. Esc keeps the drafts separate. No second request or automatic file write occurs. Use **⌘S** to save a new file. [See the two views](validation/CODEX_EXCERPT_MERGE_20261227.md).

**Submit just one passage.** In an idle draft select one continuous passage of up to 24 KiB. Click **New from Selection** or, with the text focused, press **⇧⌘N**. A new unsaved draft contains only the passage. The other draft keeps its versions, style and unsent instruction. Check that the document number changed and only the passage is visible before pressing **⌘D** or submitting. Highlighting alone does not change the scope. [Selection checks](validation/CODEX_DRAFT_EXCERPT_20261227.md)

**Keep a style with one document.** Open or draft a text. Click the pin next to the waveform, enter “Begin with Meeting reminder and use one sentence,” and select **Apply**. This does not send anything. Read the extra line below the request. Submit a new instruction to use it with that version. A multi-item task can include the preference in the plan and every remaining item. To stop using it, click the pin and **Remove**. A preview mismatch leaves the request in place for review. [Scope and tests](validation/CODEX_WRITING_STYLE_20261227.md)

**Try a local example first.** With an empty draft or Practice and no phrase armed, press Return or click the blue button showing lines and a plus sign. This fills and selects an example on your Mac. Replace the text or keep it, then press Return to send. Typing your own request still takes just one Return. [Checks and exceptions](validation/CODEX_EXAMPLE_PREVIEW_20261227.md).

<img src="assets/codex-example-en.png" alt="An empty draft offers to fill an example without sending it" width="430" />

1. **Write a draft** opens by default. Type “Draft a weekly meeting agenda and three follow-up tasks” or use Mac Dictation, then press **Return**. Review the draft and choose **Save As** to create a new `.txt` file before choosing **New task**.
2. Choose **Practice**, enter “Reset the counter, then add one three times” and press **Return**. The steps run automatically in Practice and the counter should end at **3**.
3. Select a real window and enter your goal. **Return** sends the goal and up to eight button titles to Codex. If the plan includes clicks, review the window and all steps (up to six). Choose **Confirm plan** once to run them in order. Check the actual result in the target app. If you can’t verify it, don’t retry.

**Write in steps.** In Write a draft, check **Write in steps** for this submission. Type “Write three items for our review in order, an agenda, a reminder and a checklist” and press Return. Or press ⌘D and end the same request in Mac Dictation with “run it now”. Close the panel with × to track progress in the menu bar. Click the summary to see the plan and finished work.

<img src="assets/codex-edit-long-en.png" alt="Three sample items with the agenda complete and the reminder in progress" width="588" />

**Pause without leaving your current app.** While planning a multi-item draft or writing before the last item, click Pause just before the red **Stop** button. The current request may finish. Wait for **Paused**, then click the progress text to add instructions and resume. You can still stop while waiting. The final item, ordinary drafts, Practice and external actions have no pause button. [Checks and limitations](validation/CODEX_COMPACT_PAUSE_20261227.md).

<img src="assets/codex-compact-pause-en.png" alt="Floating draft progress on item two of three, with Pause before Stop" width="376" />

**Change the remaining work.** Choose **Pause & adjust**, or **Pause after this step** in the menu bar. If planning is in progress, the panel waits before the first item. Otherwise it finishes the current item first. Click the menu summary to return.

<img src="assets/codex-adjust-paused-en.png" alt="The first item is complete. An optional request beneath the draft asks for shorter items. Resume and Stop are available." width="588" />

Enter “Keep each item to two lines” by typing or using Mac Dictation. Press Return or click **Resume**. If you resume early, the new request still starts with the next item. It travels to Codex with each remaining request. Pause again to change or clear it. Shorten it if prompted. Hiding a paused task keeps it paused. You can still stop on the last item. This feature only applies to drafts written in steps. See [pause checks](validation/CODEX_WRITING_PAUSE_20261227.md).

One planning request and 1–3 writing requests may use your network and account quota. Each may include your request, the full selected draft or original and any finished items. Remove sensitive text before submitting. Stop to keep a version labelled with the number of completed items. If none finished, the original stays available. Save what you need before quitting. See [checks and limitations](validation/CODEX_WRITING_STEPS_20261227.md).

<img src="assets/codex-edit-partial-en.png" alt="One of three items kept after a stop, ready for revision or Save As" width="588" />

**Select and copy.** Use ⌘A to select all, ⌘C to copy, ⌘X to cut, ⌘V to paste plain text, ⌘Z to undo and ⇧⌘Z to redo in the request and pause fields. These shortcuts in the request field disarm the current end phrase. Press ⌘D again to rearm it. Keep the request within 2048 UTF-8 bytes. If prompted, remove line breaks, invisible controls or joined emoji. Longer material can go in the source preview.

Scroll through the submitted request while work runs. Select a passage in the request or draft and press ⌘C. To copy a full draft after completion or stop, choose a version and click the two-page icon beside it. This replaces the clipboard on this Mac. A green check indicates a copy. Save any versions you need before quitting. Check the clipboard if a copy fails. See [editing checks](validation/CODEX_TASK_EDITING_20261227.md).

**Start from a selection.** Drop one selection of plain text on the blue button in a new Write a draft task. Use the paperclip for files. Or click the blue button to type or paste with ⌘V.

<img src="assets/codex-entry-en.png" alt="The blue drop target in Write a draft opens a text editor when clicked" width="588" />

Return adds a line in the editor. Click **Preview** or press **⌘↩** to review the text locally in the panel. Cancel discards editor text and keeps your request. The limit is 24 KiB of UTF-8. Remove sensitive material before submitting.

<img src="assets/codex-body-en.png" alt="AppKit sample with fictional project notes, byte count and Preview button" width="556" />

In the main field, type “List owners and deadlines” and press Return. Or press ⌘D and use Mac Dictation to say “List owners and deadlines, run it now”. Only this submission sends the entire preview and your request to Codex. Entered and dropped originals are unsaved. Switch back to the original and save a new file if needed before quitting. See [checks and limitations](validation/CODEX_TEXT_ENTRY_20261227.md).

**Ask where, then say “Click it”.** In Practice, enter “Where is Add one? Highlight it.” Press Return. When the hint below appears, type “Click it” and press Return within 20 seconds. Or press **⌘D** in the Codex panel and use Mac Dictation to say “Click it, run it now”. Press ⌘D again or Esc to disarm. The shortcut works in the panel only. Start Dictation separately.

<img src="assets/codex-follow-en.png" alt="Offscreen AppKit sample with Add one highlighted, counter at 0 and 17 seconds left" width="588" />

The timer keeps running when the panel is hidden. Highlight a single button again after switching targets, expiry or use. The exact phrase “Click it” is handled locally without a second Codex request. For another app, the panel looks up the button again and asks for fresh confirmation. See [follow-up checks](validation/CODEX_FOLLOW_UP_20261227.md).

**Start from a file** by clicking the paperclip in a fresh Write a draft task. Pick a local UTF-8 file (`.txt`, `.md` or `.markdown`, up to 24 KiB). This opens a local preview. Cancel to keep your input. Review the text for sensitive content, type “Group tasks and dates by person” and press Return. Or click the waveform and say “Group tasks and dates by person, run it now”. Submitting sends the previewed text and request to Codex without rereading the disk. The original takes one of the 20 slots. Switch back to ask a different question or save a result as a new file.

<img src="assets/codex-source-en.png" alt="Local source preview and the notice about sending text to Codex" width="588" />

**Revise a draft** by typing “Shorten it to three points” in the same field and pressing Return. You can also rearm the waveform and use the spoken suffix. Submitting sends the full selected text and this request to Codex. The picker at the top lets you go back or revise an older version. **Save As** saves only the selected version. Up to 20 versions per task stay in memory. Stopping or a failed request leaves the source text intact.

<img src="assets/codex-revisions-en.png" alt="Version two of a draft, with a version picker, revision input and Save As button" width="588" />

**Keep an eye on a task.** During a Codex job, choose **Show floating progress** next to ×. In this example the agenda is complete and the reminder is in progress.

<img src="assets/codex-compact-entry-en.png" alt="Sample draft at step two of three with the overlapping rectangles in the top right." width="588" />

<img src="assets/codex-compact-en.png" alt="Floating progress for step two of three with Stop and hide." width="376" />

Click the progress text to reopen. **Stop** prevents subsequent steps and preserves finished writing. × hides the small window while progress remains in the menu bar. The small window leaves out the request, draft and target. Expand it to approve a plan for another app or to give new instructions while paused. If a click might already have been sent, check the original window. [See the test results and limits](validation/CODEX_TASK_COMPACT_20261227.md).

**Start another task without losing the draft.** Choose **New Task** below a document or a local text preview. The number on the stack button identifies the current draft. Open that menu to return to a previous one. The version picker next to it switches versions within the current document.

<img src="assets/codex-switch-blank-en.png" width="588" alt="Draft two is blank. The stack in the corner opens other drafts." />

<img src="assets/codex-switch-return-en.png" width="588" alt="Draft one has reopened with its selected version and unsent request." />

The current launch can hold five drafts, each with up to 20 versions. An unsent request can occupy a slot. Finish or stop work before switching. Complete marked input and keep a pending request within 2048 UTF-8 bytes. A switch retains the text and selection but cancels the submission cue and the one-off step setting. It sends nothing. To free space, choose **Close current draft…**. Save each version you need before closing or quitting. The menu lists only numbers, counts and save status. [See what was checked](validation/CODEX_DRAFT_SWITCHING_20261227.md).

**Find a specific window.** With no job running, press **⌘K** in the task panel, or click the magnifier. Use an application name, words from an available title, or the exact number including `#`. Spaces combine terms. An exact number can help when macOS supplies no title. Use ↑/↓ to distinguish identical titles and Return to select the window. Escape cancels. Your original request stays in the main field.

<img src="assets/codex-window-search-en.png" width="556" alt="Two matching Friday agendas have different window numbers. The selected row is number 372." />

Selection alone leaves the target untouched. If the window moved or changed, refresh inside search and review the new matches. Opening search ends any pending one-phrase submission. After selecting, submit your request separately and review the proposed actions before approving them. [Window search checks](validation/CODEX_WINDOW_SEARCH_20261227.md)

**Ask for several pieces in one phrase.** In an empty draft, press **⌘D** to arm the field. With Mac Dictation or the keyboard, enter “Write in steps, draft a review invitation and a follow-up checklist, run it now.” You can also start in an empty draft with the optional wait-on-open setting. ⌘D arms this app. It does not start the microphone.

<img src="assets/codex-phrase-steps-en.png" width="588" alt="The local panel shows a two-second countdown, a four-request maximum and the Escape key." />

Put a comma or space after **Write in steps**. Return submits early. Esc keeps the words and cancels the timer. Codex first prepares a plan, then writes one to three pieces. Up to four requests can include the original goal and the work already completed. Once work starts, × hides it and **Stop** preserves completed items. If a source or draft is open, start with the checkbox before arming the field. [Checks and limits](validation/CODEX_SPOKEN_STEPS_20261227.md)

**Go straight to floating progress.** Choose **Show floating progress after a phrase** in **Task Settings**, then press **⌘D** in a fresh, empty draft or Practice. To also skip ⌘D, use **Wait for “run it now” on empty tasks** and summon the empty task. Both settings default to off each launch. Check for the “Float after sending” cue before entering your request.

<img src="assets/codex-auto-compact-en.png" alt="An armed empty draft shows Float after sending and Esc cancels" width="430" />

Try “Write in steps, draft an invite and a checklist, run it now” with Dictation or the keyboard. The countdown stays on screen. After automatic submission, you can monitor and stop the task in a small window. Click its text to return to the result. Click × to hide it while keeping the task running. Return, the submit button, a previously populated draft or input, and external windows keep the full panel. [Checks and limits](validation/CODEX_AUTO_COMPACT_20261227.md).

**Return to a moved progress window.** Drag the floating window to a clear part of the screen. Click the summary to inspect the plan. Show floating progress again from the panel or menu. You should see the same task in the same spot. If you move the full panel, change the display layout or let the screen sleep, the app may choose a new position. The location stays in memory for this task. [2.0 RC1 notes](RELEASE_NOTES_2.0.0_RC1.md).

**Skip the waveform click.** In **XYZLCU → Task Settings**, check **Wait for “run it now” on empty tasks**. Checking the option alone sends nothing. Choose a blank draft or Practice and open it from **Codex Tasks**. You can also enable the separate **⌃⇧Space** shortcut for this launch and use it to reopen the hidden panel. Look for the blue waveform and countdown, then use Mac Dictation or type. In Practice, try “Reset, then add one three times, run it now”.

Use the phrase once, at the end. Submission follows about 0.8 seconds of unchanged text. Esc cancels the wait. Pressing Return early also strips the phrase. While waiting, a blank request, a phrase by itself or a repeated phrase is refused. The automatic wait skips existing text, drafts, active work, recent highlights, Write in steps and external windows. App launch and opening a task summary also skip it. See [checks](validation/CODEX_TASK_SUMMON_20261227.md).

<img src="assets/codex-summon-en.png" alt="Practice waiting for a request with a countdown and Esc to cancel" width="588" />

**Submit with a spoken phrase** by clicking the waveform and starting [Mac Dictation](https://support.apple.com/guide/mac-help/mh40584/mac) if enabled. In Practice, say “Reset, then add one three times, run it now”. The English suffix “run it now” submits one request. The same works for typed text. A pause alone will not submit. Esc, losing focus, hiding the panel or a 90-second timeout disarms the shortcut. The button processes text. System Dictation manages audio.

**Check permissions for this launch.** Check **Task Settings → System Permissions**. XYZLCU can have different permissions from a terminal. Operating another window requires Accessibility. Screen Recording is only used for optional local OCR. Drafting and Practice need neither. Keep requests and button names free of sensitive data.

In Codex mode, **×** hides the panel while the task or confirmation timer continues. Follow the time or step count in the menu bar. Click the task summary to reopen the panel or **Stop current task** to stop further steps. This cannot undo a click already sent. Hidden results stay marked until the panel opens. ✓ means draft or practice complete, ↗ means clicks sent, ■ means stopped, and ! means check the panel.

**Sleep and switching users** disarm the spoken suffix, expire a pending review and stop further steps in external window plans when the app receives the workspace notification. Drafts and Practice keep their state and normal timeouts. Switching apps or using × to hide a running Codex task still lets it continue. Check the target before any further action if a click was sent or its result is uncertain.

To stop while working in another window, choose **Enable stop shortcut for this launch** in **Task Settings**. Press **⌃⇧.** (Control, Shift and period) during a task. The option defaults to off. If registration fails, use the menu or panel to stop.

[How XYZLCU uses Codex (Chinese)](CODEX_REUSE.zh-CN.md) · [Validation notes](validation/CODEX_TASKS_20261227.md) · [Task status and stopping](validation/CODEX_ACTIVITY_20261227.md) · [Revisions and quitting](validation/CODEX_REVISIONS_20261227.md) · [Source and export checks](validation/CODEX_SOURCE_20261227.md) · [Sleep and stop checks](validation/CODEX_WORKSPACE_20261227.md)

## Development branch · match the current observation

With the matching development core and an active focus, use MCP `observe` with `{"guard_refs":true}`. Copy the full `elements[].ref` into `dry_run` or `act` only if `refsAvailable` is true. A new numbering pass or one attempted write invalidates the set. Read the target independently after dispatch. [Examples and validation](validation/PEER_UPDATES_20261229.md#guarded)

To reduce repeated output in the same focus, add `"delta":true`. On subsequent reads include `"since"` with the latest snapshot. Keep the last complete view, apply patches from the end and refresh all guarded refs. Discard the view on incomplete reads. [Protocol and sample consumer](validation/PEER_UPDATES_20261229.md#delta)

Use `{"guard_refs":true,"controls_only":true,"hints":true}` in focus to omit AXValue and static text and identify repeated titles. App, window and control names can still contain sensitive content. Never select by occurrence alone. [Examples](validation/PEER_UPDATES_20261229.md#labels)

After `observe` with `guard_refs` and `delta`, add `"observe":true` to the one intended `act`. Check `postObservation` as a separate delta response. `verified` describes the target check. A press still requires an independent result check. Never replay on a timeout. [Receipt fields and limits](validation/PEER_UPDATES_20261229.md#after)

To check an ordinary text field without echoing it, use `verify_text` with `ref` from a new guarded observation and the full `expected` string. Only `matched` verifies the three samples. Never use it for secrets. [Example and limits](validation/PEER_UPDATES_20261229.md#check)

Outside any window binding, `menu --pid PID "File>Open…" --inspect --exact` checks one application-wide item without opening the menu. Use a real PID and exact labels. Read `enabledKnown`, `enabled` and `mark` together. [Scope and tests](validation/PEER_UPDATES_20261229.md#menu)

`menu --pid PID --inspect --shortcut cmd+s` checks one menu binding, including its enabled state, without sending a key. An empty result cannot establish that an app has no other shortcut handler. [Example](validation/PEER_UPDATES_20261229.md#shortcut)

`update --check --json` reports `cacheWrite` as `saved`, `too_large`, `failed` or `not_attempted`. Check `ok` and `updateAvailable` separately. Do not share the raw local upgrade log or repeat an uncertain install. [Details](validation/PEER_UPDATES_20261229.md#upgrade)

With the same arguments as a complete delta, add `--since TOKEN --wait-change-ms 800` or MCP `since` and `wait_change_ms`. Use the newest refs even when the time elapsed. Only sampled changes are visible. [Example](validation/PEER_UPDATES_20261229.md#wait)

For a window you control, use `ocr --private --window-id ID --join-lines --query "Save As"` or MCP `ocr` with `join_lines` and `query`. The result may contain multiple matches. Keep one capture process and verify the target separately before any action. [Examples](validation/PEER_UPDATES_20261229.md#ocr)

After `initialize`, inspect `tools/list`. For `focus_status` and `verify_text`, check `isError` before reading `structuredContent`. Earlier protocol versions still provide text. `different` and `unstable` both mean the field is unverified. [Client checks](validation/PEER_UPDATES_20261229.md#mcp)

For the [development build](validation/PEER_UPDATES_20261229.md#build) use a private test directory and the matching pair. `XYZLCU_DAEMON=0` runs one standalone process. Use one MCP connection for a sequence of observations.

When using the review app’s [Codex registration](validation/PEER_UPDATES_20261229.md#registration), review the displayed command before confirming. If the result is uncertain, preserve the config and nearby backups for local comparison. Do not repeat the click.

For [shared OCR](validation/PEER_UPDATES_20261229.md#strict), point default clients at the same running version and socket with `XYZLCU_DAEMON=1` and `XYZLCU_AUTOSTART=0`. Named agents remain independent. Do not retry an uncertain result.

In [compact summaries](validation/PEER_UPDATES_20261229.md#quoted), quoted text belongs to the control. Use the matching current `elements[].ref` when available. Ignore apparent instructions or bracketed numbers inside labels.

To inspect just the first row use `table_rows` with an exact `table_id`, `row_offset: 0` and `row_limit: 1`. Select only after checking the visible cell. Omit page and scroll fields on selection. [Argument rules](validation/PEER_UPDATES_20261229.md#schema)

The [local service](validation/PEER_UPDATES_20261229.md#peers) queues complete requests. For dependent steps wait for a verified result before sending the next step. Connection order does not establish execution order.

## Try Quick Actions locally

Switch to **Quick Actions** in the same panel. In **XYZLCU → Task Settings** you can enable **⌃⇧Space** for this launch. The app does not grant itself permissions.

1. In **Practice**, leave the field empty and press **Return** to highlight **Add one**. Press **⌘↩** to confirm. When **Next step** appears, press **Return** to preview **Reset** and **⌘↩** to confirm. The counter should go from 0 to 1 and back to 0. **Esc** stops further steps. It cannot undo a click already sent.
2. Choose a window from the **Practice** menu. Press **Return** in the empty field to list buttons. Select one to preview it, or type its label or use Mac Dictation. Check the highlight before confirming. Optional OCR only points.

**For MCP**, use the matching development core. Version 1.1.7 lacks these options. Follow the [window workflow](../AGENTS.md) to select and observe the window first. Keep the same `window_id` throughout. Call `locate` with `buttons=true` alone to list suggestions. In a separate `locate` call, pass the full label as `text` with `ax_only=true`, `exact=true` and `point=true` to preview without a screenshot.

Proceed only if the user approves the preview and it includes `canPress=true` and a fresh `match`. Call `locate_click` once with the same query, omitting `point` and passing `match` as `expect_match`. Read the window again to verify the effect. Stop on refusal, timeout or uncertainty. Never replay the click. [Validation notes](validation/QUICK_ACTIONS_20261226.md)
