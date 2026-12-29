<div align="center">

# XYZLCU

**Fast, background-first macOS Local Computer Use (CLI + MCP + Menu-Bar Agent)**

[![Release](https://img.shields.io/badge/release-v1.1.7-2563eb?style=flat-square)](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.7)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal%20(arm64%20%7C%20x86__64)-111827?style=flat-square&logo=apple)](https://github.com/brandy2015/XYZLCU/releases/latest)
[![Swift & C](https://img.shields.io/badge/Swift%20%26%20C-native-F05138?style=flat-square&logo=swift&logoColor=white)](Sources/)
[![MCP](https://img.shields.io/badge/MCP-stdio%20tools-10b981?style=flat-square)](docs/validation/MCP_DOCTOR.md)
[![i18n](https://img.shields.io/badge/i18n-12%20Languages%20%2B%20RTL-6366f1?style=flat-square)](Integrations/AgentControlCenter/Resources/)
[![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)](LICENSE)

<p>
<strong>English</strong> · <a href="README.zh-CN.md">简体中文</a> · <a href="docs/i18n/README.zh-Hant.md">繁體中文</a> · <a href="docs/i18n/README.ja.md">日本語</a> · <a href="docs/i18n/README.ko.md">한국어</a> · <a href="docs/i18n/README.de.md">Deutsch</a> · <a href="docs/i18n/README.fr.md">Français</a> · <a href="docs/i18n/README.es.md">Español</a> · <a href="docs/i18n/README.pt-BR.md">Português (Brasil)</a> · <a href="docs/i18n/README.it.md">Italiano</a> · <a href="docs/i18n/README.ru.md">Русский</a> · <a href="docs/i18n/README.ar.md">العربية</a>
</p>

</div>

---

**XYZLCU** lets a terminal or Model Context Protocol (MCP) client—such as **Codex**, **Claude**, or **Cursor**—inspect and operate a macOS window while you keep using your mouse and keyboard in another app. Requires **macOS 13+** (Universal `arm64` + `x86_64`).

> **Development review · December 29** · [What changed, how to test it and known limitations](docs/validation/PEER_UPDATES_20261229.md). The installation links below still point to published builds.

## Codex tasks in XYZLCU

**RC3 pre-release** · Use **XYZLCU → Launch at Login** in the menu bar. The app checks the current user's setting in macOS. If the menu points to System Settings, use **Open at Login** to add or remove XYZLCU. A recognized login launch leaves the panel closed. [Checks and limitations](docs/validation/LOGIN_ITEM_20261228.md)

**[v2.0.0-rc.3 pre-release](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.3)** · [Universal ZIP](https://github.com/brandy2015/XYZLCU/releases/download/v2.0.0-rc.3/xyzlcu-v2.0.0-rc.3-macos-universal.zip) · [SHA256SUMS](https://github.com/brandy2015/XYZLCU/releases/download/v2.0.0-rc.3/SHA256SUMS)

Move **XYZLCU.app** into Applications.  Open **XYZLCU.app** to start in **Write a draft**. Reopen it from Spotlight or choose **Codex Tasks** from the XYZLCU menu. The same menu shows progress and **Stop current task**. **Task Settings** groups session shortcuts, phrase options and the permission status. [Build and verification](docs/validation/XYZLCU_UNIFIED_20261227.md).

The app includes its task helper. The same ZIP includes the CLI and MCP pair. Starting with RC2, all tasks use the main app. Save drafts and quit earlier versions before replacing them. This pre-release is ad-hoc signed and unnotarized. [Migration and checks](docs/release-notes/v2.0.0-rc.3.md) · [Stable v1.1.7](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.7).

**Try one phrase** in an empty draft. Click **One phrase** beside the hint. Once the timer appears, dictate or type “Write in steps, draft an invitation and a follow-up checklist, run it now”. Press Esc within two seconds to cancel. Once it starts, click the red button to stop or the progress label for details. This applies once. In empty Practice, try “Reset, then add three times, run it now”.

Press Return in an empty field for an editable local example. Press Return again to send. To use your own request, type “Draft a meeting agenda and three tasks” and press Return. Follow the outline and review the finished text. Try “Shorten it to three points”. Submitting a revision sends the selected draft and the new request to Codex. Switch versions at the top and choose **Save As** to save the selected text.

<img src="docs/assets/codex-tasks-en.png" alt="Practice plan with step 3 of 4 active and a Stop button." width="588" />

<img src="docs/assets/codex-strip-practice-en.png" alt="Practice step 3 of 4 with a Stop button and the current step outlined" width="376" />

- **Write in steps** in the draft panel. Check it once and ask “Draft an invitation and a follow-up checklist for Friday’s review.” Codex plans 1–3 items and writes them in order. Hide the panel and track progress in the menu bar. Stop to keep finished items. Up to four requests may each include your selected text and earlier items.
- **Adjust work in progress**. Click Pause beside the red Stop button in floating progress, **Pause & adjust** in the panel, or **Pause after this step** in the menu bar. Once paused, open the task. Add “Keep each remaining item to two lines” and press Return. Finished items stay intact.
- **Edit and copy** with ⌘A, ⌘C, ⌘X, ⌘V, Undo and Redo in the request and pause fields. Scroll through the original request while work runs. After completion or stop, the copy button next to the version replaces this Mac’s clipboard with the full draft.
- **Work from your own text** by dropping selected text on the blue button in Write a draft. Or click it, paste and press **⌘↩** for a local preview. Use the paperclip for a local UTF-8 text or Markdown file. The limit is 24 KiB. Review it and ask “List owners and deadlines”. Submitting shares the full text and request with Codex. Save the result as a new file.
- **Start on opening** by checking **Wait for “run it now” on empty tasks** in **Task Settings**. Open an empty draft or Practice from **Codex Tasks** or the optional **⌃⇧Space** shortcut. Once the timer appears, dictate or type a request ending in “run it now” within 90 seconds. The option lasts for this launch.
- **Submit a spoken request** by choosing **Practice**, clicking the waveform and using [Mac Dictation](https://support.apple.com/guide/mac-help/mh40584/mac). Say “Reset, then add one three times, run it now”. In English, “run it now” submits this one request. You can also type and press Return.
- **Follow up** in Practice. Ask “Where is Add one? Highlight it.” When a single button is marked, type “Click it” and press Return within 20 seconds. Or press **⌘D** in the Codex panel and use Mac Dictation to say “Click it, run it now”. A click in another app always needs fresh approval.
- **Keep progress visible** while using other apps. Choose the overlapping rectangles beside × during a Codex task. Click the progress text to reopen or the red **Stop** to cancel later steps. × hides the panel and leaves the task running.
- **Switch drafts** without discarding the first one. Choose **New Task** after writing or previewing text. Use the numbered stack at the top left to return. Up to five drafts stay in memory during this run. Save any versions you need before quitting.
- **Find a window** with **⌘K** or the magnifier beside the window picker. Search by app, available title or exact `#123` number. Use ↑/↓ and Return. The panel keeps your request. Selection sends nothing to Codex and triggers no button press.
- **Start a plan in one phrase** in an empty draft. Press **⌘D**, then dictate or type “Write in steps, draft an invitation and a checklist, run it now.” Watch the two-second countdown. Esc keeps the words and cancels submission. This starts up to four Codex requests. For an existing document, first check **Write in steps**.
- **Keep progress in sight**. In **Task Settings**, enable **Show floating progress after a phrase** for this launch, then arm an empty draft or Practice. Automatic submission opens the small progress window with Stop. Return and manual submission keep the full panel open.
- **Make a checklist from a screenshot.** In an empty draft, use the paperclip to choose a local PNG up to 8 MiB. Correct or remove text in the local review, then click **Preview**. Submit a separate instruction to send only that text and the instruction to Codex.
- **Use the keyboard** while the writing panel is active. Press **⌘O** in a blank draft to choose one text file or PNG. Press **⌘S** to save the displayed version as a new file, or **⌘N** to keep the document and start another one. Use the numbered document button to switch back.
- **Give yourself another second to stop.** In **Task Settings**, turn on **Preview each button for 1 second longer** before submitting a Practice or window task. The floating panel shows the step being previewed. Changes apply to the next submission and reset on quit. Writing and approval deadlines stay the same.
- **Resume with a spoken note**. Once writing is paused, expand the panel and press **⌘D** beside the note. Dictate or type “Two lines each, resume now.” If you expanded a paused floating window, the spoken cue returns you to that spot. Press ⌘D again within two seconds to stay paused. Press Return for a manual resume in the full panel, or Esc to stop the task.
- **Keep a writing preference for one draft.** Once the text is visible, click the pin beside the waveform. Enter “Lead with the decision and use short sentences” and choose Apply. This stays in memory for that draft across versions and goes to Codex with each submission for it. Click the pin again to edit or remove it.
- **Work on a passage.** Select a continuous passage in the draft and click **New from Selection** or press **⇧⌘N** while the text has focus. Check the new draft before submitting. Highlighting alone still leaves the full original in scope.
- **Stop the task you see.** The menu checks that the action still belongs to that task. While writing, the timer runs through the current item and stops counting when the app is waiting for your guidance.
- **Confirm the current step.** After reopening the panel or switching tasks, check the displayed plan again. An earlier Stop, Confirm, Next, Pause or Resume button cannot act on a replacement offer.
- **Ask about a passage.** Select text in an XYZLCU draft and press **⇧⌘D**. Check the separate preview. Type or dictate a request with the ending shown in the panel. You have two seconds to cancel with Esc. Only the excerpt and your request go to Codex. [Try it](docs/validation/CODEX_EXCERPT_VOICE_20261227.md).
- **Put the revision back in context.** Click **Compare to original** on a completed excerpt. Review both highlighted passages. **Create version** adds a local draft with just that replacement. The original file and previous versions stay intact. [See the comparison](docs/validation/CODEX_EXCERPT_MERGE_20261227.md).
- **Bring back progress.** With a live Codex task hidden, choose **Show floating progress** in the XYZLCU menu. The strip returns without opening the full panel. Review deadlines keep running. [See the checks](docs/validation/CODEX_RESTORE_PROGRESS_20261227.md).
- **Start from the panel.** In a blank draft or Practice, **One phrase** arms just this request. Type or dictate a task ending in “run it now”. Automatic submission opens the strip. Return keeps the full panel open. [Try it](docs/validation/CODEX_PANEL_PHRASE_20261227.md).
- **Work with several notes** Open two drafts. Click the draft number and choose **Combine drafts**. Check the versions to use, review the new text and click **Create draft**. The originals and their instructions stay separate. Your next submission sends the new text with your request. [Example and checks](docs/validation/CODEX_DRAFT_COLLECTION_20261227.md).
- **Ask about a whole draft** Leave the request empty with no text selected and choose **Ask about full text**. Check **Write in steps** first if you want a plan. The cue sends the displayed version and request after two seconds and shows floating progress. Esc cancels during the countdown. [Example and limits](docs/validation/CODEX_FULL_PHRASE_20261227.md).
- **Read each step at a glance.** A filled segment marks a past step, an outlined segment marks the current one, and thin lines show what’s left. In a paused writing task with an empty note, click the waveform to add an instruction like “Keep the checklist to two lines, resume now”. [Progress and pause checks](docs/validation/CODEX_PROGRESS_STEPS_20261227.md).
- **Show progress after confirming.** With an external button plan open, check **Float after approval** and inspect each step. Choose **Confirm plan** to begin. The option applies only to the current review and clears when you hide it. [Owned window checks](docs/validation/CODEX_APPROVAL_PROGRESS_20261227.md).
- **Check the cue and the window.** When a cue is armed, XYZLCU holds common negative endings such as “don't run it now” and leaves the words in the editor. Use Esc to cancel a new request or ⌘D to cancel a pending spoken note. For external buttons, compare the separate window number above the steps with the number selected in ⌘K. [Examples and checks](docs/validation/CODEX_REVIEW_AND_CUE_20261227.md)
- **Keep the progress window where you put it.** Drag it aside and click its text to see the plan. Return to floating progress for the same task and it opens where you left it. Moving the full panel or starting a new task resets the position. [2.0 RC1 notes](docs/RELEASE_NOTES_2.0.0_RC1.md).
- **Run in the background** by clicking ×. Check elapsed time or steps in the menu bar. Click the task summary to reopen. A hidden result stays marked until viewed. ✓ means draft or practice complete, ↗ means clicks sent, ■ means stopped, and ! asks you to check the panel.
- **Stop** with Esc or **Stop** in the panel, or **Stop current task** in the menu bar. In **Task Settings**, optionally choose **Enable stop shortcut for this launch** to use **⌃⇧.** during a task. Stopping prevents later steps. Already dispatched clicks cannot be undone.
- **Choose a visible window** to plan against its buttons. Submitting sends your goal and up to eight button labels to the signed-in Codex CLI bundled with ChatGPT on Mac. Codex may use the network. Keep sensitive data out of requests and labels. Review the whole plan before approving clicks. The app rechecks the target at every step, up to six steps. Verify the outcome in the target app.

[2.0 RC1 checks](docs/validation/XYZLCU_2_0_0_RC1_20261227.md) · [Build and try the preview](docs/AGENT_QUICKSTART.md) · [GitHub implementation notes in Chinese](docs/CODEX_REUSE.zh-CN.md) · [Task validation](docs/validation/CODEX_TASKS_20261227.md) · [Menu and stop checks](docs/validation/CODEX_ACTIVITY_20261227.md) · [Revisions and quit checks](docs/validation/CODEX_REVISIONS_20261227.md) · [Source and export checks](docs/validation/CODEX_SOURCE_20261227.md) · [Sleep and stop checks](docs/validation/CODEX_WORKSPACE_20261227.md) · [Follow-up checks](docs/validation/CODEX_FOLLOW_UP_20261227.md) · [Text entry checks](docs/validation/CODEX_TEXT_ENTRY_20261227.md) · [Writing in steps](docs/validation/CODEX_WRITING_STEPS_20261227.md) · [Pause and resume checks](docs/validation/CODEX_WRITING_PAUSE_20261227.md) · [Editing and copy checks](docs/validation/CODEX_TASK_EDITING_20261227.md) · [Summon checks](docs/validation/CODEX_TASK_SUMMON_20261227.md) · [Floating progress checks](docs/validation/CODEX_TASK_COMPACT_20261227.md) · [Draft switch checks](docs/validation/CODEX_DRAFT_SWITCHING_20261227.md) · [Window search checks](docs/validation/CODEX_WINDOW_SEARCH_20261227.md) · [Spoken step checks](docs/validation/CODEX_SPOKEN_STEPS_20261227.md) · [Automatic progress checks](docs/validation/CODEX_AUTO_COMPACT_20261227.md) · [Pause in floating progress](docs/validation/CODEX_COMPACT_PAUSE_20261227.md) · [Editable example checks](docs/validation/CODEX_EXAMPLE_PREVIEW_20261227.md) · [Single invocation and expiry](docs/validation/CODEX_ONE_PHRASE_20261227.md) · [PNG text review](docs/validation/CODEX_IMAGE_TEXT_20261227.md) · [Draft key and save checks](docs/validation/CODEX_DRAFT_KEYS_20261227.md) · [Preview and Stop](docs/validation/CODEX_BUTTON_PREVIEW_20261227.md) · [Spoken guidance checks](docs/validation/CODEX_SPOKEN_GUIDANCE_20261227.md) · [Return to progress](docs/validation/CODEX_GUIDANCE_RETURN_20261227.md) · [Writing preferences and preview checks](docs/validation/CODEX_WRITING_STYLE_20261227.md) · [Selection scope](docs/validation/CODEX_DRAFT_EXCERPT_20261227.md) · [Stop and timing checks](docs/validation/CODEX_STOP_AND_TIME_20261227.md) · [Panel actions and countdown](docs/validation/CODEX_PANEL_ACTIONS_20261227.md) · [Ask about selection](docs/validation/CODEX_EXCERPT_VOICE_20261227.md) · [Local merge](docs/validation/CODEX_EXCERPT_MERGE_20261227.md) · [Restore progress checks](docs/validation/CODEX_RESTORE_PROGRESS_20261227.md) · [Panel phrase checks](docs/validation/CODEX_PANEL_PHRASE_20261227.md) · [Draft collection](docs/validation/CODEX_DRAFT_COLLECTION_20261227.md) · [Full-text cue](docs/validation/CODEX_FULL_PHRASE_20261227.md) · [Step progress checks](docs/validation/CODEX_PROGRESS_STEPS_20261227.md) · [Floating progress after confirmation](docs/validation/CODEX_APPROVAL_PROGRESS_20261227.md) · [Window identity and cue checks](docs/validation/CODEX_REVIEW_AND_CUE_20261227.md)

## Quick Actions · offline mode

Switch to **Quick Actions** in the same panel for local commands with per-step confirmation. Reopen from **XYZLCU → Codex Tasks** or enable **⌃⇧Space** in **Task Settings** for this launch.

<img src="docs/assets/quick-actions-en.png" alt="Step 1 in Practice. Add one is highlighted and awaits confirmation." width="588" />

1. **Try it locally.** Leave the field blank and press Return. Check that **Add one** is highlighted, then press **⌘↩**. Press Return again to preview **Reset** and **⌘↩** to confirm. Expect 0 → 1 → 0.
2. **Pick a window.** Use the **Practice** menu to choose a visible window. Press Return in the empty field to see button suggestions. You can also type “Click Export” or “Where is Save?” or use [Mac Dictation](https://support.apple.com/guide/mac-help/mh40584/mac) if enabled. The panel uses Accessibility first. Optional OCR only points.
3. **Review each click.** Selecting a button previews its location. Confirm within 20 seconds. Look up the control again if the window or target changes. **Esc** stops later steps. Check the target app for any effect already dispatched.

Build the unpublished 2.0.0-dev.2026122901 from this checkout with the commands below. The second command writes only `build/XYZLCU-2.0.0-dev.2026122901/XYZLCU-2.0.0-dev.2026122901.zip`. Supply a new absolute output directory on repeat builds. This ad-hoc build includes its task helper. It is unnotarized and the build does not install it. See the [quickstart](docs/AGENT_QUICKSTART.md) and [local command checks](docs/validation/QUICK_ACTIONS_20261226.md).

```sh
XYZLCU_ADHOC=1 XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_xyzlcu.sh
```

## Interface Showcase — `XYZLCU.app` (v1.1.7)

The redesigned **XYZLCU** menu-bar control center includes a native card-based **Readiness Check** window, passive permission & MCP diagnostics, one-click Codex MCP registration, live latency telemetry, and **12 native languages** (including full Arabic RTL mirroring) with instant menu-bar switching.

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/assets/agent-readiness-en.png" alt="XYZLCU Readiness Check (English)" width="100%" /><br />
      <sub><b>English</b> — Readiness Check (All Ready)</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/agent-readiness-zh-hans.png" alt="XYZLCU Readiness Check (Simplified Chinese)" width="100%" /><br />
      <sub><b>简体中文</b> — 就绪检查与一键配置</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/agent-readiness-ar-rtl.png" alt="XYZLCU Readiness Check (Arabic RTL)" width="100%" /><br />
      <sub><b>العربية (RTL)</b> — Full Right-to-Left Layout</sub>
    </td>
  </tr>
</table>

## Core Capabilities

| Area | Highlights |
| --- | --- |
| **main · 2.0.0-dev.2026122901** | Unreleased build 50 combines RC5 with guarded refs, observation deltas and one-shot OCR. [Merge checks](docs/validation/MAIN_MERGE_20261229.md) |
| **Safari · RC5** | Local RC5 (49, unpublished) can wait for web text in a bound window and press a reviewed button once. Capture preflight and a real window probe have separate results. [Evidence and limits](docs/validation/SAFARI_WEB_RC5_20261229.md) |
| **User control · local RC4, unpublished** | A background drag yields if you start dragging a window. After a shared pointer move, your input during an explicit wait can stop the next step. Panels recover after a display change once you release the mouse. Paste checks ownership before restoring the clipboard. [Reproduction, checks and limits](docs/validation/SKYDIVE_HANDOFF_RC4_20261229.md) |
| **Window dragging · local development** | Drag the top grip or app icon to move the panel. Drag the floating progress icon to reposition it. Local mode remembers the position for one reopen on the same screen. New pointer gestures and mouse playback yield to a held button. [Original comparison](docs/validation/WINDOW_DRAG_20261228.md) · [Concurrent dragging, deadlines and limits](docs/validation/WINDOW_DRAG_20261229.md) |
| **Docking and takeover · local development** | Drag near the top left, center or right and release to snap. Hold ⌥ to move freely, or right-click a drag handle to choose a position. In Codex mode, X hides the panel and Stop ends the current task. With the monitor active, two separate Esc presses within one second request an emergency stop. Queued work stops at the next checkpoint, even with `--continue-on-error`. [Behavior, tests and recovery](docs/validation/SKYDIVE_TAKEOVER_20261229.md) |
| **External window dictation · local development** | [Permission preflight and checks](docs/validation/VOICE_CHROME_20261228.md). Codex checks Accessibility before arming or submitting. [Focused reference actions](docs/validation/VOICE_CHROME_20261228.md#chrome) passed a separate Chrome counter test. [Installed RC3](docs/validation/VOICE_CHROME_20261228.md#rc3-live) executed one confirmed Chrome click from test text. Live speech awaits an audio input. |
| **Launch at Login · RC3 pre-release** | [Opt in from the menu bar](docs/validation/LOGIN_ITEM_20261228.md). A login launch runs no Codex task. The local ad-hoc build reported an unavailable service and offers System Settings. |
| **Guarded references · development** | In focus, `observe --guard-refs` or MCP `guard_refs=true` binds each ref to a single numbering pass. A new observation or attempted write retires the set. [Usage and checks](docs/validation/PEER_UPDATES_20261229.md#guarded) |
| **Focused AX deltas · development** | `observe --delta` and then `--delta --since TOKEN` can omit unchanged lines and controls. Incomplete observations retire the baseline. [Protocol and tests](docs/validation/PEER_UPDATES_20261229.md#delta) |
| **Control labels · development** | `observe --controls-only --hints` skips AXValue and static text and marks ambiguous labels in the focused window. Window and control names remain visible. [Checks](docs/validation/PEER_UPDATES_20261229.md#labels) |
| **Read after action · development** | After `observe --guard-refs --delta`, use `act --observe` to get one fresh view of the same window. Target identity, provider status and field matching are separate. [Receipts and tests](docs/validation/PEER_UPDATES_20261229.md#after) |
| **Expected text check · development** | Focused MCP `verify_text` or `value --ref REF --equals -- TEXT` compares three AX samples without returning the field or expected text. [Contract and results](docs/validation/PEER_UPDATES_20261229.md#check) |
| **Application menus · development** | `menu --inspect` reads the selected item without activation. `--exact` distinguishes `Open` and `Open…`. Missing or disabled AXEnabled blocks a press. [Mark evidence and limits](docs/validation/PEER_UPDATES_20261229.md#menu) |
| **Menu shortcut lookup · development** | `menu --inspect --shortcut cmd+s` shows the unique advertised binding, including disabled items. A late duplicate or an incomplete search stops menu dispatch. [Coverage](docs/validation/PEER_UPDATES_20261229.md#shortcut) |
| **Upgrade diagnostics · development** | The menu shows a localized category or exit code. `update --check --json` reports `cacheWrite` separately. [Local tests](docs/validation/PEER_UPDATES_20261229.md#upgrade) |
| **Wait for a focused change · development** | `observe --delta --since TOKEN --wait-change-ms 800` watches the same projection. MCP accepts `wait_change_ms`. [Examples and limits](docs/validation/PEER_UPDATES_20261229.md#wait) |
| **Window OCR phrases · development** | `ocr --join-lines` joins nearby words for read-only queries. `--fast --lang en-US` opts into fast recognition if supported. [Evidence and process limits](docs/validation/PEER_UPDATES_20261229.md#ocr) |
| **Structured MCP reads · development** | After negotiating `2025-06-18`, `focus_status` and `verify_text` return validated JSON plus the existing text. [Client tests](docs/validation/PEER_UPDATES_20261229.md#mcp) |
| **Earlier review build** | `2.0.0-dev.20261229` · build 48. The review client preserves installed daemons on version mismatch. [Build checks](docs/validation/PEER_UPDATES_20261229.md#build) |
| **Codex registration · branch** | Confirm the command once. Concurrent writers stop, existing entries stay intact, and the app checks the exact backup and saved bytes. [52 isolated cases](docs/validation/PEER_UPDATES_20261229.md#registration) |
| **Shared OCR and MCP · branch** | `XYZLCU_DAEMON=1` keeps tools on a matching daemon or returns an error. Malformed mismatch replies stop the request. [Routing tests and remaining cross-process timeout](docs/validation/PEER_UPDATES_20261229.md#strict) |
| **Compact labels · branch** | Blank titles fall through to descriptions or identifiers. Quoting keeps a control on one line. [Native and Unicode checks](docs/validation/PEER_UPDATES_20261229.md#quoted) |
| **MCP arguments · branch** | First table row is index `0`. Table limits, guarded text and observation tokens are described for clients. [SDK checks](docs/validation/PEER_UPDATES_20261229.md#schema) |
| **Local service · branch** | Four connections can receive input and two replies can drain while commands remain serial. [Slow peer checks](docs/validation/PEER_UPDATES_20261229.md#peers) |
| **Daemon & Batch** | Resident daemon (`xyzlcu serve`), `batch` / local `plan` (`run_plan`) with on-Mac waits and assertions, and 5 speed profiles (`normal` / `fast` / `turbo` / `instant` / `hyper`). |
| **Background Control** | Non-foreground `type`, `key`, selector or coordinate `click`, `scroll`, `drag`, and `stroke --background` via Accessibility APIs, plus optional `--unminimize-restore`. |
| **XYZLCU.app · RC2 pre-release** | [One application](docs/validation/XYZLCU_UNIFIED_20261227.md) combines the control center, Codex drafts, progress and Stop. The [universal ZIP](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.2) includes the matching task helper and command pair. |
| **Codex tasks · published RC1** | The [original task panel](docs/validation/CODEX_TASKS_20261227.md) [drafts and revises documents](docs/validation/CODEX_REVISIONS_20261227.md), [writes in steps and keeps completed items](docs/validation/CODEX_WRITING_STEPS_20261227.md), [previews an example on empty Return](docs/validation/CODEX_EXAMPLE_PREVIEW_20261227.md), [pauses from floating progress](docs/validation/CODEX_COMPACT_PAUSE_20261227.md), [accepts changes between steps](docs/validation/CODEX_WRITING_PAUSE_20261227.md), [shows progress and Stop in a floating panel](docs/validation/CODEX_TASK_COMPACT_20261227.md), [switches between drafts kept in memory](docs/validation/CODEX_DRAFT_SWITCHING_20261227.md), [finds a window locally](docs/validation/CODEX_WINDOW_SEARCH_20261227.md), [starts a writing plan with one phrase](docs/validation/CODEX_SPOKEN_STEPS_20261227.md), [opens floating progress on phrase submission](docs/validation/CODEX_AUTO_COMPACT_20261227.md), [offers floating progress for a single phrase](docs/validation/CODEX_ONE_PHRASE_20261227.md), [previews editable on-device PNG text](docs/validation/CODEX_IMAGE_TEXT_20261227.md), [opens, saves and parks drafts with the keyboard](docs/validation/CODEX_DRAFT_KEYS_20261227.md), [adds optional time to preview each button](docs/validation/CODEX_BUTTON_PREVIEW_20261227.md), [resumes paused writing with a one-time note](docs/validation/CODEX_SPOKEN_GUIDANCE_20261227.md), [returns to a moved progress strip](docs/validation/CODEX_GUIDANCE_RETURN_20261227.md), [keeps a preference per draft](docs/validation/CODEX_WRITING_STYLE_20261227.md), [starts an independent draft from a selection](docs/validation/CODEX_DRAFT_EXCERPT_20261227.md), [checks the menu action against the active task and excludes paused time](docs/validation/CODEX_STOP_AND_TIME_20261227.md), [binds panel controls to the presented task or step](docs/validation/CODEX_PANEL_ACTIONS_20261227.md), [previews and submits one selected passage by cue](docs/validation/CODEX_EXCERPT_VOICE_20261227.md), [compares and merges a revision locally](docs/validation/CODEX_EXCERPT_MERGE_20261227.md), [restores hidden floating progress](docs/validation/CODEX_RESTORE_PROGRESS_20261227.md), [offers a one-time phrase in the panel](docs/validation/CODEX_PANEL_PHRASE_20261227.md), [combines chosen versions in a new local draft](docs/validation/CODEX_DRAFT_COLLECTION_20261227.md), [opens floating progress for an explicit full-text cue](docs/validation/CODEX_FULL_PHRASE_20261227.md), [shows step markers and opens a paused note](docs/validation/CODEX_PROGRESS_STEPS_20261227.md), [offers a floating strip after plan confirmation](docs/validation/CODEX_APPROVAL_PROGRESS_20261227.md), [shows the target number and holds common negated cues](docs/validation/CODEX_REVIEW_AND_CUE_20261227.md), [remembers the floating window position per task](docs/validation/XYZLCU_2_0_0_RC1_20261227.md), [accepts a phrase on opening](docs/validation/CODEX_TASK_SUMMON_20261227.md), [supports editing and copying](docs/validation/CODEX_TASK_EDITING_20261227.md), works from [entered or dropped text](docs/validation/CODEX_TEXT_ENTRY_20261227.md) or [local files](docs/validation/CODEX_SOURCE_20261227.md) and proposes button plans for Practice or one selected window. The [menu bar](docs/validation/CODEX_ACTIVITY_20261227.md) shows progress and unread results and offers an optional stop shortcut. After highlighting one button, [“Click it”](docs/validation/CODEX_FOLLOW_UP_20261227.md) starts one local follow-up. [Sleep and session changes](docs/validation/CODEX_WORKSPACE_20261227.md) disarm the spoken suffix and stop further steps in external button plans. Operating another app requires Accessibility for this launch context. |
| **Quick Actions & MCP · 2.0 RC1** | Review up to six local steps. MCP `locate` can list `buttons` or highlight a pinned control with `ax_only` and `point`. A reviewed `locate_click` rechecks `expect_match` before AXPress. Checked clicks require a full label. [Validation](docs/validation/QUICK_ACTIONS_20261226.md) |
| **On-Device Vision OCR** | Native Apple Vision OCR (`ocr`, `ocr --private`, `find --ocr`, `click --ocr`, `locate`) with zero cloud dependency. AX grounding is tried before OCR. In 2.0 RC1, out-of-bounds OCR regions and failed crops return `OCR_INVALID_REGION` before recognition. Vision uses the remaining command budget and discards late results. Cancellation is best effort. Successful responses time capture, preparation and recognition separately. [Isolated probe](codex.md#ocr-20261226) · [Owned window](docs/validation/QUICK_ACTIONS_20261226.md) |
| **Browser DOM Bridge** | Opt-in `dom` bridge for Chrome/Electron (local CDP) and Safari JavaScript. |
| **Safety & Visuals** | Capture-invisible overlays (`sharingType = .none`), physical mouse takeover abort, double-Esc emergency stop, loop breaker, `guide` read-only mode, `session-scope` allowlist & clipboard guard, `screenshot --private`, and six-stage latency telemetry. |
| **Unified Mobile Control** | `xyzlcu mobile` wrapping iOS Simulator (`simctl`) and Android (`adb`), composable inside `batch`. |
| **XYZLCU.app** | Menu-bar control center with redesigned Readiness Check: one-click Accessibility & Screen Recording guidance, Finder reveal, 1.5 s auto-polling, Screen Recording relaunch button, inline emergency-stop resume, and one-click Codex MCP registration with config backup & JSON copy. |
| **12-Language i18n** | Full native localization (`en`, `zh-Hans`, `zh-Hant`, `ja`, `ko`, `de`, `fr`, `es`, `pt-BR`, `it`, `ru`, `ar` RTL) with instant menu-bar switching and zero restart. |
| **Live stream & checked clicks** | Resident in-memory frame stream (`xyzlcu stream`, MCP `live_latest_frame`), AX-checked clicks (`checked-click` / `checked_click`), and `xyzlcu live` bridges to OpenAI Realtime and Gemini Live. See [Live Mode](docs/LIVE_MODE.md). |
| **MCP Integration** | `xyzlcu-core mcp` exposes stdio tools including `run_plan`, `locate`, `locate_click`, `drag`, `stroke`, live stream, and `checked_click` across 3 protocol versions; optional `lane` isolates concurrent agents. `xyzlcu doctor --mcp` verifies binary, handshake, `focus_status`, and client registration. |
| **Update Monitor & Upgrade** | Automatic GitHub Release monitoring in `XYZLCU.app` (on launch + every 6 h, toggleable) with one-click verified upgrade in the menu bar, Readiness UI, and CLI (`xyzlcu update` / `xyzlcu upgrade`), enforcing SHA-256 and Developer ID (`9GZYHL8TWB`) verification before install. |

Released in `v1.1.0`: `hyper` speed, resident frame stream, AX-checked clicks, `xyzlcu live`, plus the live-benchmark fixes. See [Changelog](CHANGELOG.md) and [Live Mode](docs/LIVE_MODE.md).

## Quick Start

### 1. Install or Upgrade (Release `v1.1.7`)

Download `xyzlcu-v1.1.7-macos-universal.zip` and `SHA256SUMS` from [GitHub Releases](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.7):

```sh
shasum -a 256 -c SHA256SUMS
unzip xyzlcu-v1.1.7-macos-universal.zip
cd xyzlcu-v1.1.7-macos-universal
./install.sh
xyzlcu --version && xyzlcu --client-version
```

The release ZIP is the complete package: `xyzlcu`, `xyzlcu-core`, and the full universal menu-bar app `XYZLCU.app` (signed with Developer ID Application, Team 9GZYHL8TWB), plus `install.sh`. `./install.sh` installs `~/.local/bin/xyzlcu` + `xyzlcu-core` and `/Applications/XYZLCU.app`, removes a legacy `/Applications/XYZLCU Agent.app`, and launches the menu-bar app. No Swift/Xcode build is needed.

Both commands should report `1.1.7`. To roll back to the previous installed pair at any time, run `./build.sh --rollback` or `python3 scripts/install_pair.py --rollback`.

### 2. Build from Source

The installation steps below are for release tag `v1.1.7`. See the [RC2 guide](docs/AGENT_QUICKSTART.md#codex-tasks-in-xyzlcu) for the unified task panel.

```sh
./build.sh --install
xyzlcu --version
```

### 3. Install `/Applications/XYZLCU.app` (Stable Local Signing)

Use `XYZLCU_AGENT_STABLE=1` so macOS Accessibility and Screen Recording grants persist across rebuilds:

```sh
AGENT_STAGE="$(mktemp -d /tmp/xyzlcu-agent-XXXXXX)" && rm -rf "$AGENT_STAGE"
(cd Integrations/AgentControlCenter && XYZLCU_AGENT_STABLE=1 ./build.sh "$AGENT_STAGE")
rm -rf "/Applications/XYZLCU.app"
ditto "$AGENT_STAGE/XYZLCU.app" "/Applications/XYZLCU.app"
rm -rf "/Applications/XYZLCU Agent.app"  # remove the legacy bundle name, if present
rm -rf "$AGENT_STAGE"
open "/Applications/XYZLCU.app"
```

### 4. Connect MCP & Verify Readiness

```sh
# Register with Codex CLI (or click "Register" inside XYZLCU Readiness Check)
codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp

# Or print JSON config for Claude Desktop / Cursor / other MCP clients
xyzlcu mcp-config

# Run full 4-layer MCP health check
xyzlcu doctor --mcp
```

## Documentation

| Document | Description |
| --- | --- |
| [Agent Quickstart](docs/AGENT_QUICKSTART.md) ([中文](docs/AGENT_QUICKSTART.zh-CN.md)) | Connect Codex, Claude, or Cursor and run your first background edit. |
| [User Guide](docs/USER_GUIDE.md) ([中文](docs/USER_GUIDE.zh-CN.md)) | Focus mode, window locks, permissions, and troubleshooting. |
| [XYZLCU Control Center](Integrations/AgentControlCenter/README.md) | Menu-bar controls, Readiness UI, stable local signing, and 12-language i18n. |
| [MCP Doctor](docs/validation/MCP_DOCTOR.md) | Four-layer `xyzlcu doctor --mcp` diagnostics and registration rules. |
| [Live Mode](docs/LIVE_MODE.md) | `hyper` speed, resident frame stream, AX-checked clicks, and `xyzlcu live`. |
| [Changelog](CHANGELOG.md) | Release history including `v1.1.7`, `v1.1.6`, `v1.1.5`, `v1.1.4`, `v1.1.3`, `v1.1.1`, `v1.1.0`, `v1.0.1`, and `v1.0.0`. |
| [Security](SECURITY.md) · [Contributing](CONTRIBUTING.md) | Security model, permissions, and contribution guidelines. |

## What's New in `v1.1.7`

- **Legacy cleanup**: `xyzlcu cache status` and `xyzlcu cache clean [--dry-run]` now also cover old XYZLCU leftovers: the `macctl` alias and versioned `xyzlcu-<version>` / `xyzlcu-core-<version>` binaries in `~/.local/bin`, old versions under `~/.local/lib/xyzlcu` (the empty directory is removed), `saved-*` backups and other stale entries in `~/.local/bin/.xyzlcu-install`, the legacy `/Applications/XYZLCU Agent.app`, non-socket `xyzlcu-*` temp files in `/tmp`, and old scratch screenshots, HTML/text dumps and QA binaries left directly in `~/.xyzlcu`. Use `--no-legacy` to clean caches only. The output adds `legacyFiles`, `legacyBytes`, `legacyPaths`, `removedLegacy` and `legacyFreedBytes`.
- **Always kept**: `~/.local/bin/xyzlcu`, `~/.local/bin/xyzlcu-core`, `.xyzlcu-install/active`, the rollback slot `previous` (and anything they reference), in-progress `.stage-*` installer directories, `/Applications/XYZLCU.app`, sockets and lock files, and runtime state such as `agent-control.json`, sessions and transactions.
- **Menu and upgrades**: the menu-bar `清理缓存` item shows and removes caches plus legacy leftovers, and `install.sh` (also used by `xyzlcu upgrade`) runs the same cleanup after installing, so upgrades stay clean. Set `XYZLCU_SKIP_LEGACY_CLEANUP=1` to skip it during installation.

## What's New in `v1.1.7`

- **Cache cleanup**: `xyzlcu cache` (or `xyzlcu cache status`) reports cleanable caches under `~/.xyzlcu`: old screenshots in `store_shots`, `shots` and `captures`, temporary `tmp`/`cache` directories, rotated `latency.jsonl.*` backups, and the excess of an oversized `latency.jsonl`. `xyzlcu cache clean [--dry-run]` removes them and trims `latency.jsonl` to its newest 1,000 samples. Runtime state and configuration such as `agent-control.json`, sockets, locks and update status are never deleted.
- **Bounded latency log**: `latency.jsonl` is trimmed atomically to the newest 1,000 samples once it exceeds 512 KB, so it no longer grows without bound.
- **Lower menu-bar idle CPU**: the latency summary is cached by the log's modification time and size, and only the last 64 KB is read when it changes. The idle daemon probe runs every 10 s instead of every 5 s, and immediately when the menu opens.
- **Clean Cache in the menu**: `守护进程与更新` / `Daemon & Updates` gains `清理缓存` / `Clean Cache`, showing the cleanable size and the freed size after cleanup, localized in all 12 languages.
- The README note that described the bundled `XYZLCU.app` as ad-hoc signed now says it is signed with the official Developer ID.

## What's New in `v1.1.5`

- **Compact menu-bar dropdown**: the `XYZLCU.app` menu is reorganized into a shorter, native macOS layout (about 40% shorter) with no features removed.
- **Header**: a 32×32 pt app icon, the bold `XYZLCU` title with the `v1.1.5` version capsule, a higher-contrast subtitle, and one unified status pill (for example `● 运行中 · 开放`) instead of two stacked badges.
- **Telemetry card**: the four status lines under "Security & Scope" become one rounded translucent card showing mode, app scope and clipboard state on the first row, and the dispatch state plus monospaced p50/p95 latency on the second.
- **Speed tier**: the section title and the active tier hint share one line above the five-tier segmented control.
- **Quick controls**: `人工接管` (or `恢复派发` when paused, stopped or taken over) and `紧急停止` (or `重置接管 / 循环熔断` when halted) sit side by side in one two-button bar.
- **Submenus**: `Guide 只读模式` and `允许剪贴板读写` stay at the top level; the other controls move into `控制与策略` / `Control & Policy`, `守护进程与更新` / `Daemon & Updates` and `语言` submenus, localized in all 12 languages including Arabic RTL.
- **Menu-bar logo rendering**: the vector status-item logo is rasterized into 1x and 2x bitmap representations so it displays reliably in the menu bar.

## What's New in `v1.1.4`

- **Menu-bar logo**: the plain-text `XYZLCU` status item is now a crisp vector template logo (a macOS window with a pointer arrow) that adapts to light and dark menu bars, with a small stop badge during Emergency Stop and a dot badge when an update is available.
- **Logo and version in the menu**: the dropdown header shows the `XYZLCU` app icon and a `v1.1.4` version capsule beside the title, in all 12 languages including Arabic RTL.

## What's New in `v1.1.3`

- **Native macOS app icon**: `XYZLCU.app` now ships the silver-metal app icon `AppIcon.icns` (`CFBundleIconFile`), shown in Finder, the Dock, and System Settings.
- **Official Developer ID signing**: `xyzlcu`, `xyzlcu-core`, and `XYZLCU.app` in the release package are signed with `Developer ID Application: Dalian Xinyuzhi Software Development Co., Ltd. (9GZYHL8TWB)` and the hardened runtime (secure timestamp), so macOS Accessibility and Screen Recording grants stay stable across upgrades on every Mac. `build.sh`, `Integrations/AgentControlCenter/build.sh`, and `scripts/package_release.sh` pick up a valid Developer ID Application certificate automatically (override with `XYZLCU_SIGN_IDENTITY` / `XYZLCU_AGENT_SIGN_IDENTITY`) and fall back to local/ad-hoc signing for contributors without one; `XYZLCU_AGENT_ADHOC=1` still forces ad-hoc.
- The Readiness UI "Signing identity" row and `xyzlcu doctor --mcp` recognize a Developer ID signature as stable.
- `scripts/verify_release_archive.py` accepts and records Developer ID signatures (`signature: "developer-id"`, authority, team identifier) as well as ad-hoc contributor archives, and verifies `XYZLCU.app/Contents/Resources/AppIcon.icns`.

## What's New in `v1.1.1`

- **Complete release package**: every GitHub Release ZIP (`xyzlcu-vX.Y.Z-macos-universal.zip`) now bundles the full universal menu-bar app `XYZLCU.app` (12 languages, signed with the official Developer ID) together with `xyzlcu`, `xyzlcu-core`, and a new `install.sh` that installs the CLI pair and `/Applications/XYZLCU.app` in one step, without building on the target Mac.
- The menu-bar app bundle is named `XYZLCU.app` (previously `XYZLCU Agent.app`); the bundle identifier `com.xyztech.xyzlcu.agent.control` is unchanged.
- `scripts/package_release.sh` builds the complete archive, and `scripts/verify_release_archive.py` now requires and verifies the bundled `XYZLCU.app` and `install.sh`.

## What's New in `v1.1.0`

- **5th speed tier `hyper`**: above `instant`, with zero artificial waits, coalesced typing, skipped overlay animation blocking, and a 12-language menu-bar switch (中文「超瞬」). Guide mode, focus locks, `--lane`, and background zero-focus-steal isolation stay enforced.
- **Resident live frame stream**: `xyzlcu stream start|stop|status|frame` and MCP `live_stream_*` / `live_latest_frame` keep a ScreenCaptureKit capture in an in-memory ring buffer.
- **AX-checked clicks**: `checked-click`, `click --verify-target`, and MCP `checked_click` snap drifted coordinates to the labelled control or refuse beyond `--max-drift-pt`.
- **Realtime bridge**: `xyzlcu live` connects OpenAI Realtime and Gemini Live sessions; API keys are read only from environment variables. See [Live Mode](docs/LIVE_MODE.md).
- **Skydive-parity controls (PR #6)**: local `plan` / MCP `run_plan`, multi-agent `--lane` isolation, `locate` / `locate-click`, and background `drag` / `stroke --points`; fixes for background selector clicks, minimized `focus` + `--unminimize-restore`, `--assert-no-contention`, and `ocr --private`.
- **44 MCP tools**, and fixed HTML language switchers across all 12 READMEs.
