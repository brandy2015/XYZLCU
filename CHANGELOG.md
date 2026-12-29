# Changelog

## 2.0.0-dev.2026122901 · build 50, unreleased

- Integrate the RC5 window and Safari work with guarded observation, menu checks, bounded daemon reads and isolated OCR. Canonicalize the worker executable path before exact comparison. [Validation](docs/validation/MAIN_MERGE_20261229.md)

## 2.0.0-rc.5 · local candidate, build 49, unpublished (2026-12-29)

- Support scoped AX web reads, boolean AX text output, compact maximums and the dump alias.
- Add stable text sampling and a single reviewed press with an explicit uncertain result on missed postconditions. Keep real application and session contention gates.
- Separate screen capture preflight from an opt-in focused probe. [Validation](docs/validation/SAFARI_WEB_RC5_20261229.md)

## 2.0.0-rc.4 · local candidate, build 48, unpublished (2026-12-29)

- Dragging a window can interrupt an in-flight PID gesture. A shared move now carries its last dispatched coordinate across waits within the same CLI or MCP sequence. Clicks, typing and scrolling during explicit shared-pointer waits can also block later steps.
- Recover panel and progress positions after a display change, including a change during a drag or while a sheet is open. Keep the current task and its confirmation deadline.
- `movewin` checks the original window, reachable top edge and independently observed geometry. Restricted global mouse input checks the foreground app and the app under the pointer.
- Check clipboard read and write scope before menu paste. Preserve a newer copy when clipboard ownership changes. Reject incomplete replay key pairs before posting. [Validation and limits](docs/validation/SKYDIVE_HANDOFF_RC4_20261229.md)

## Unreleased · GitHub follow-up

- [Guarded observation refs](docs/validation/PEER_UPDATES_20261229.md#guarded) reject stale numbering, relabelled controls and cross-window reuse. Strict action parsing rejects malformed presses. Compact traversal checks the caller’s deadline.
- [Focused AX deltas](docs/validation/PEER_UPDATES_20261229.md#delta) send bounded edits to summary lines and controls, with full fallback for a missing base or an expensive patch. Includes an offline Python consumer.
- [Controls-only reads and label hints](docs/validation/PEER_UPDATES_20261229.md#labels) skip value acquisition or annotate ambiguous labels on request. Both choices are part of the comparison scope.
- [Action receipts and opt-in post-action observations](docs/validation/PEER_UPDATES_20261229.md#after) distinguish provider replies, target identity, stable exact text and verified no-ops. Preserve dispatch evidence on command expiry. Guarded actions require direct AXPress or whole-field AXValue.
- [Read-only `verify_text`](docs/validation/PEER_UPDATES_20261229.md#check) checks three exact UTF-16 samples, with separate missing and unstable results. Comparison output omits both strings and their lengths. Guarded batch headings omit argument text.
- [Application menu inspection and literal titles](docs/validation/PEER_UPDATES_20261229.md#menu) check the selected owner, role and title, refuse disabled or unconfirmed items, and distinguish a stable mark change from provider acceptance. Empty path components and empty aliases now fail.
- [Menu shortcut preflight](docs/validation/PEER_UPDATES_20261229.md#shortcut) reads a single keyboard equivalent. The menu route scans the bounded tree, rechecks the key and enabled state, and stops on duplicates, incomplete metadata or a failed press.
- [Bounded upgrade diagnostics](docs/validation/PEER_UPDATES_20261229.md#upgrade) add localized failure categories, private output and a separate `cacheWrite` result. A late cache read cannot replace a newer status.
- [Bounded wait for a delta](docs/validation/PEER_UPDATES_20261229.md#wait) adds `wait_change_ms` to `observe`. It samples the same window, checks the command deadline and discards intermediate output if the binding changes.
- [Read-only OCR phrase queries](docs/validation/PEER_UPDATES_20261229.md#ocr) keep duplicate hits, report source indices and check the capture process. Fast mode checks every requested language against the local Vision request. Separate persistent capture processes can still contend.
- [MCP structured read results](docs/validation/PEER_UPDATES_20261229.md#mcp) add checked objects beside existing text for `focus_status` and `verify_text` after `2025-06-18` negotiation. Malformed argument containers are refused before dispatch.
- [Development identity](docs/validation/PEER_UPDATES_20261229.md#build) aligns client, core and menu at `2.0.0-dev.20261229` (build 48). Preserve a mismatched running daemon during development. Keep `v1.1.7` as stable and `v2.0.0-rc.3` as the last published candidate at the time of this review.
- [Codex registration](docs/validation/PEER_UPDATES_20261229.md#registration) distinguishes comments from existing tables, gates concurrent app writers and checks the backup and saved file after a confirmed append.
- [MCP daemon selection](docs/validation/PEER_UPDATES_20261229.md#strict) now enforces the requested shared route and keeps malformed or contradictory version replies uncertain in both clients.
- [Compact AX labels](docs/validation/PEER_UPDATES_20261229.md#quoted) use nonblank titles, descriptions or identifiers and quote control text. Controls-only views still skip value reads.
- [MCP field constraints](docs/validation/PEER_UPDATES_20261229.md#schema) allow the first table row and describe bounded fields. Invalid page, selection and scroll combinations are refused before forwarding.
- [Local service I/O](docs/validation/PEER_UPDATES_20261229.md#peers) accepts four peers and holds two reply permits. Execution is serial. Explicit stop waits for replies already being sent.

## 2.0.0-rc.3 — Launch at Login ([GitHub pre-release](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.3), build 47, 2026-12-28)

- Choose **Launch at Login** in the XYZLCU menu. The checkmark follows macOS. Pending approvals and unavailable status offer System Settings. No login item is registered on startup.
- A login event keeps the task panel and first-run guide closed. Manual open and reopen still show the panel. [Test evidence and limits](docs/validation/LOGIN_ITEM_20261228.md)

## 2.0.0-rc.2 — One XYZLCU app ([GitHub pre-release](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.2), 2026-12-27)

- Open XYZLCU to write with Codex. Return to the same panel via Spotlight or the menu. Follow progress and stop a task from the control center. Session shortcuts, phrase options and permission status are under Task Settings.
- The universal ZIP includes one XYZLCU.app with its matching task core, plus the CLI and MCP pair. RC2 retires separate Quick distribution. The previous local preview script delegates to the unified builder.
- Verify the embedded executable against the packaged core. See [test evidence](docs/validation/XYZLCU_UNIFIED_20261227.md) and [upgrade instructions](docs/release-notes/v2.0.0-rc.2.md). The stable channel stays at v1.1.7.

## 2.0.0-rc.1 — Codex tasks in XYZLCU Quick ([GitHub pre-release](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.1), 2026-12-27)

- Start a draft or Practice plan from one typed or dictated instruction. Follow progress in a floating window or the menu bar. Pause multi-item writing between steps, add instructions and keep completed items when stopping.
- Require explicit selection and review before external button actions. Recheck the numbered target and retain uncertainty after a dispatched action. Separate OCR capture failures from recognition timeout and reject late results.
- Preserve a dragged progress window across detail views on the same display for the current task. Moving the full panel, screen interruption and a new task invalidate the saved position.
- Mark the app, core and client as `2.0.0-rc.1` for the opt-in pre-release. Check the numeric bundle version and the exact candidate marker together. The ad-hoc binaries are unnotarized. Stable remains v1.1.7. [Release notes](docs/RELEASE_NOTES_2.0.0_RC1.md) · [Validation](docs/validation/XYZLCU_2_0_0_RC1_20261227.md).

## 1.2.0-dev.38 — Check window numbers and ambiguous cues (local development preview, 2026-12-27)

- The full review shows a separate, fixed-width window number above the actions. A changed target label stops new dispatches. Choose the window explicitly and compare its number before confirming.
- In the earlier preview, a negated ending could queue a request on Return or after the timer. The armed editor now keeps common negations and punctuation-only input local with a localized message. Corrections cancel the old timer and preserve the text. [Checks and limitations](docs/validation/CODEX_REVIEW_AND_CUE_20261227.md).

## 1.2.0-dev.37 — Floating progress after confirmation (local development preview, 2026-12-27)

- Add **Float after approval** for an external button plan with an existing review. Keep confirmation on the full panel. Clear the checkbox when the review closes or changes and preserve the original deadline.
- Check a synchronous Stop when the strip first appears, the separate review for each plan, stale controls and numeric readback using only owned windows. `XYZLCU_TEST_SAMPLE_PLAN=1` rehearses the optional signed-in probe with a fixed planner.
- [Checks and test boundaries](docs/validation/CODEX_APPROVAL_PROGRESS_20261227.md).

## 1.2.0-dev.36 — Step progress and paused notes (local development preview, 2026-12-27)

- Show up to six past, current and remaining positions in the floating strip. Keep step counts, Stop and expansion usable on narrow displays and in right-to-left languages. An uncertain result never fills a track.
- Add a single-use waveform for a fully paused writing task with an empty note. Recheck the current task, pause, screen and editor after expansion. Keep unsent notes, Stop and ordinary expansion independent.
- [Scope, fixtures and local results](docs/validation/CODEX_PROGRESS_STEPS_20261227.md).

## 1.2.0-dev.35 — Explicit full-text cue (local development preview, 2026-12-27)

- Add an explicit **Ask about full text** action for the current complete version. Preserve the ordinary waveform, Return, the separate step checkbox and the opt-in treatment of external windows.
- Check the draft, version, item mode, disclosure, caret, editor and displayed bytes. Wait two seconds after the cue. Keep completed items after Stop, with no automatic replay. [Examples and evidence](docs/validation/CODEX_FULL_PHRASE_20261227.md).

## 1.2.0-dev.34 — Combine chosen draft versions (local development preview, 2026-12-27)

- Review selected texts from the current session in an AppKit sheet. Choose two to four complete versions and create a separate unsaved source, with no initial selections or automatic submission.
- Preserve the other texts, pending prompts, versions and draft styles. Validate version identity and displayed bytes before switching. Decline oversize and stale previews. [Examples and verification](docs/validation/CODEX_DRAFT_COLLECTION_20261227.md).

## 1.2.0-dev.33 — One phrase from the panel (local development preview, 2026-12-27)

- A visible button in a fresh built-in draft or Practice uses the existing one-shot phrase and progress strip. Rotate it on cancellation, target changes and collapse. Reject detached callbacks and protect existing text, composition and external approval.
- Recheck status labels and hit targets at both widths, keep the full Practice title alongside the four-digit counter and use short localized hints. [Checks and examples](docs/validation/CODEX_PANEL_PHRASE_20261227.md).

## 1.2.0-dev.32 — Restore hidden progress (local development preview, 2026-12-27)

- Reopen a live hidden progress strip from the Quick menu without bringing up the full panel. Keep its last position while the original display and usable area match.
- Scope the summary, Pause, Stop and restore actions to the current physical menu item and task. Renew restore offers on each hide and separate active and terminal controls. [Scope and evidence](docs/validation/CODEX_RESTORE_PROGRESS_20261227.md).

## 1.2.0-dev.31 — Review an excerpt in context (local development preview, 2026-12-27)

- Compare the original and proposed document. Check the exact highlighted occurrence before choosing **Create version**. Both histories and pending requests are preserved. Revalidation refuses a closed, replaced or changed source and a repeated merge.
- A real signed-in edit of one synthetic passage was cancelled at review and then merged locally. A separate synthetic test exposed detached menu summary and copied pause actions. [Verification and limits](docs/validation/CODEX_EXCERPT_MERGE_20261227.md).

## 1.2.0-dev.30 — Ask about a selection (local development preview, 2026-12-27)

- A dedicated action or ⇧⌘D copies a contiguous passage into a new, unsaved local draft. Its visible scope, draft slot and first version must still match at the end of the two-second cue. Esc cancels and manual submission keeps the full panel.
- The source draft retains its style and pending instruction. Existing ⇧⌘N stays local. One signed-in revision preserved the selected team and date in a fixed test. [Results, input service diagnostics and limitations](docs/validation/CODEX_EXCERPT_VOICE_20261227.md).

## 1.2.0-dev.29 — Full-panel controls and countdown (local development preview, 2026-12-27)

- Reissue full-panel Stop per active job, Confirm and Next per step, and Pause and Resume per writing offer. Reject delayed actions after a collapse or task switch. Retain ordinary Escape and command-key behavior.
- Align countdown updates to changes in remaining whole seconds, keeping the original phrase and reference deadlines. Delayed rendering may still skip labels.
- [Evidence](docs/validation/CODEX_PANEL_ACTIONS_20261227.md) includes delayed AppKit delivery, an owned external counter, an actual Codex plan, and controlled timing comparisons.

## 1.2.0-dev.28 — Menu Stop and paused writing time (local development preview, 2026-12-27)

- Scope menu Stop and the optional shortcut callback to the active request. Refuse a detached item, a disabled item or a replaced task even if its title and progress are identical.
- Count in-flight writing until the pause takes effect. Exclude waits for guidance across multiple resumes. Keep input and review deadlines separate.
- [Evidence](docs/validation/CODEX_STOP_AND_TIME_20261227.md) includes a signed-in four-step practice plan stopped during preview three, with 2/4 retained. The separate delayed full-panel action case remains open in this build.

## 1.2.0-dev.27 — Start a draft from one selected passage (local development preview, 2026-12-27)

- Select one contiguous passage inside a draft to start an independent unsaved source. Keep the original versions, pending request and per-document preference.
- New from Selection and ⇧⌘N operate locally. The keyboard route requires the document text view to have focus. The normal submit action still sends the full active draft.
- [Selection and request isolation checks](docs/validation/CODEX_DRAFT_EXCERPT_20261227.md). No installation or permission change.

## 1.2.0-dev.26 — Keep a writing preference with one document (local development preview, 2026-12-27)

- Pin a short preference for an open draft across versions, including partial work. A new document starts blank. Applying, editing or removing a preference is local.
- Recheck the selected text version and its submission disclosure before starting a revision or a multi-item task, and again across the first request. A changed preview keeps the unsent request available for review.
- [Test scope, before and after samples](docs/validation/CODEX_WRITING_STYLE_20261227.md). The stable installation and system permissions are unchanged.

## 1.2.0-dev.25 — Resume writing in the previous floating position (local development preview, 2026-12-27)

- Expand a parked task from floating progress and press ⌘D to add a note. The countdown tells you if the next item will return to the same spot. Return, a manual Resume, opening from the menu bar or moving the parent keeps the expanded view.
- A fresh strip owns its own Stop button. Expired controls cannot stop or expand a newer strip. Content limits are checked before presentation. [Same-Mac verification and opt-outs](docs/validation/CODEX_GUIDANCE_RETURN_20261227.md).

## 1.2.0-dev.24 — Resume paused writing with a note (local development preview, 2026-12-27)

- Press ⌘D beside the note after **Write in steps** has paused. Type or dictate “Shorten the checklist, resume now.” Only a new note with a separated cue starts the two-second countdown. Press ⌘D again to stay paused or Esc to stop and keep finished items.
- The note shares the original task, deadline checks and writer. Edited text replaces the countdown, losing focus cancels it and the cue stays out of the prompt. The signed-in two-item sample retained the first item exactly. [Checks and limitations](docs/validation/CODEX_SPOKEN_GUIDANCE_20261227.md).

## 1.2.0-dev.23 — Extra time to stop a button step (local development preview, 2026-12-27)

- Opt into one extra second before each button step, with a matching stage in the menu, full panel and floating progress. Each task keeps the choice it started with. Writing, model speed and the original review deadline are unchanged.
- Recheck the active plan and the exact sample button after the wait. Stop during a progress callback prevents dispatch, and an expired review cannot be extended by a longer preview.
- [Checks](docs/validation/CODEX_BUTTON_PREVIEW_20261227.md) cover a signed-in Practice plan, isolated button changes and separately authorized owned-window tests.

## 1.2.0-dev.22 — Draft keyboard shortcuts and save checks (local development preview, 2026-12-27)

- Use ⌘O on a blank draft to choose text or PNG, ⌘S on a visible unsaved source or generated version to save a new file, and ⌘N to keep the current document and open another one. Only the focused writing panel routes these shortcuts. They do not submit a task.
- Saving now checks the selected version and exact displayed UTF-8 before and after a choice. A cancelled dialog disarms automatic phrase submission. Duplicate callbacks and existing destinations are refused.
- [Validation](docs/validation/CODEX_DRAFT_KEYS_20261227.md) separates native cancellation, simulated choice, temporary file readback and external-target refusal. Successful manual confirmation is unverified.

## 1.2.0-dev.21 — Editable text from a local PNG (local development preview, 2026-12-27)

- Select one local PNG in the existing source picker. Hide, monitor or stop local recognition. Review and edit the transcript, then preview the unsaved text before choosing to submit the task.
- Share the Vision request and cancellation path with window recognition. Keep screenshot policy and window geometry separate. Reuse the file snapshot checks and reject malformed, animated or oversized input.
- [Local validation](docs/validation/CODEX_IMAGE_TEXT_20261227.md) includes actual Vision recognition and a signed-in Codex summary of corrected synthetic text. No user image, microphone, permission change or installation.

## 1.2.0-dev.20 — One phrase with floating progress (local development preview, 2026-12-27)

- In the standalone preview, choose **One phrase with floating progress** in the menu on an empty draft or Practice. The timer and floating progress apply to one automatic submission. Leave the two launch preferences untouched.
- Check the current menu item, target, editor and request identity. Invalidate stale offers, preserve unfinished input and require the existing separate approval for external actions.
- [Local checks](docs/validation/CODEX_ONE_PHRASE_20261227.md) include the 90-second expiry and an authenticated Codex plan stopped in Practice with synthetic input. No microphone or physical menu interaction was tested.

## 1.2.0-dev.19 — Editable local examples (local development preview, 2026-12-27)

- The default first blank Return in Codex draft or Practice fills and selects an editable sample. The button, status and footer explain the action. Explicit nonempty submissions and the local practice review still work in one step.
- Suppress repeated Return or keypad Enter in the active request or guidance editor and additional mouse downs on the same Codex submit control. Preserve input method composition and single clicks.
- [AppKit comparison and evidence](docs/validation/CODEX_EXAMPLE_PREVIEW_20261227.md) include an isolated planner, 12 languages and an independent external-window check.

## 1.2.0-dev.18 — Pause writing from floating progress (local development preview, 2026-12-27)

- Pause itemized writing from the small progress window and wait for the current request. Review completed work in the full panel and add guidance before continuing. Stop remains available.
- Bind the action to a single step and progress window. Remove it on step change, pause, last item, failure, stop or teardown. Ordinary drafts, Practice, approvals and external actions have no pause offer.
- Preserve the movable icon, the full Stop target and two-way layout for narrow displays. [Evidence and scope](docs/validation/CODEX_COMPACT_PAUSE_20261227.md).

## 1.2.0-dev.17 — Automatic floating progress (local development preview, 2026-12-27)

- Opt in for this launch, then arm a new empty draft or Practice task. See the cue and full countdown before automatic submission. Keep Stop, progress and the receipt in the existing nonactivating window.
- Leave previously populated fields, revisions, external targets and manual submissions in the full panel. Turning the option off revokes the pending transition. A later opt-in applies to newly armed tasks.
- Verified with the [signed-in Practice check and isolated fixtures](docs/validation/CODEX_AUTO_COMPACT_20261227.md). No change to installation, privacy grants, activation mode or global shortcut defaults.

## 1.2.0-dev.16 — Start itemized writing from one armed phrase (local development preview, 2026-12-27)

- Use the localized **Write in steps** prefix in an empty, armed draft. The panel displays a complete example, the request budget and a two-second countdown. The existing end phrase and 90-second limit still apply.
- Require a deliberate checkbox for an existing document. Keep the input intact on cancellation and stop before regular or manual submission in the wrong target.
- Added prefix tests, ten native scenarios, a target refusal check and a live two-item preview test. [Results](docs/validation/CODEX_SPOKEN_STEPS_20261227.md).

## 1.2.0-dev.15 — Search for a window without losing the request (local development preview, 2026-12-27)

- Added a panel-local magnifier and ⌘K with bounded, multi-term search. Use arrow keys and Return or choose a row. Do not infer a window number from an app-supplied title.
- Recheck metadata before selecting. Preserve pending text and its selection, clear stale results on refusal, and end any one-shot phrase listener. The user still submits and reviews the plan separately.
- Added an offline `--windows` suite, a single-build `--all` option, and two checks with disposable app windows. See [results and limitations](docs/validation/CODEX_WINDOW_SEARCH_20261227.md).

## 1.2.0-dev.14 — Switch between drafts (local development preview, 2026-12-27)

- New Task keeps the draft and its version history in memory. The numbered menu switches, or closes the current document with an unsaved-work check. No automatic eviction or submission.
- Added inactive-draft checks for quitting and changing language. A switch resets pending voice submission and the per-request step option.
- Verified a real Codex revision in the second of two sample documents, an isolated menu and alert sequence, late results and a full set of five histories. [Evidence](docs/validation/CODEX_DRAFT_SWITCHING_20261227.md).

## 1.2.0-dev.13 — Floating task progress (local development preview, 2026-12-27)

- Added an opt-in floating view during a Codex task. It shares the menu’s progress and keeps the stop receipt available when the full panel is hidden.
- Bound Stop to the originating panel and task. A compact review has no confirmation action. External press notices survive interruption.
- Verified live planning and Stop in Practice, isolated external-window review and expiration, and 12 languages. [Checks and limitations](docs/validation/CODEX_TASK_COMPACT_20261227.md).

## 1.2.0-dev.12 — Start a task on opening (local development preview, 2026-12-27)

- Added an opt-in end phrase for explicitly summoned empty drafts and Practice in the standalone preview. Kept startup, task receipts, existing text, prior drafts and external windows out of this path.
- Show the 90-second countdown and a pending cue. While armed, Return rejects empty requests and isolated or repeated end phrases. An early Return removes the same suffix as automatic submission. Preserve typed requests on menu language changes by disabling the language menu while editing.
- [Local validation](docs/validation/CODEX_TASK_SUMMON_20261227.md) includes a real Codex Practice plan, synthetic input, timed expiry, 8 dedicated AppKit scenarios and 43 offline workflows. No installation or release.

## 1.2.0-dev.11 — Editing and copying (local development preview, 2026-12-27)

- Restored field shortcuts in the key panel, including Undo and Redo. Permit selection and copy of read-only requests and results. Disarm pending end phrases on a request editing shortcut.
- Added an explicit copy button for the selected version with a byte check before replacing the local clipboard. Preserve save state. Explain the existing UTF-8 and format limits.
- [Local checks](docs/validation/CODEX_TASK_EDITING_20261227.md) cover 525 Swift tests, four editing scenarios, 43 simulated workflows, 36 owned-window checks and the dual-architecture preview. No installation or release.

## 1.2.0-dev.10 — Pause and adjust writing (local development preview, 2026-12-27)

- Pause after planning or after the current writing item. Add an optional request for remaining items and resume from the panel. A paused task stays paused when hidden. Stop is available throughout.
- Stale menu actions cannot control a new step. An extra request that would exceed the prompt limit can be shortened before it is sent. See [checks](docs/validation/CODEX_WRITING_PAUSE_20261227.md).

## 1.2.0-dev.9 — Write in steps (local development preview, 2026-12-27)

- Added **Write in steps** for a single draft submission, with a plan and up to three individual writing requests. See progress in the menu bar or read finished items in the panel.
- Keep completed items in one version on stop, timeout or error. No version is added before the first complete item. Earlier versions remain selectable. See [checks](docs/validation/CODEX_WRITING_STEPS_20261227.md).

## 1.2.0-dev.8 — Work from selected text (local development preview, 2026-12-27)

- In Write a draft, drag selected text onto the new button, or click it to type or paste into a native editor. Press ⌘↩ to preview locally. Only submitting the request shares the preview with Codex.
- Preserve unsaved text on stop, keep it available for Save As and prevent stale or duplicate drops. File selection still uses the paperclip.
- [Local evidence](docs/validation/CODEX_TEXT_ENTRY_20261227.md) includes one live Codex summary with two verified name and date pairs, private pasteboards and synthetic drag events. No general clipboard or physical drag test.

## 1.2.0-dev.7 — Follow-up after highlighting (local development preview, 2026-12-27)

- Ask where one button is, then say “Click it” within 20 seconds. The reference is single-use and tied to the original target. A fresh review precedes any external click.
- Use ⌘D in the Codex panel to toggle one spoken suffix. The app reads completed text from the field. Mac Dictation controls the microphone.
- [Verified on this Mac](docs/validation/CODEX_FOLLOW_UP_20261227.md) with one live Codex highlight in Practice, synthetic key and text events, an elapsed countdown and a separate real AX fixture using offline planning. No standalone AX grant or physical dictation test.

## 1.2.0-dev.6 — Review expiry and workspace interruptions (local development preview, 2026-12-27)

- Disarm a pending spoken submission when the workspace reports sleep, display sleep or a user session switching out. Discard stale approvals and stop further actions on an external window. Preserve completed receipts and drafts.
- Measure the 20-second review across sleep, including inside the helper before AX dispatch. The first reviewed match sets the time limit for all steps. Require the matching core bundled with this preview.
- See [controlled interruption and timing tests](docs/validation/CODEX_WORKSPACE_20261227.md). No changes to installation, permissions or launch settings.

## 1.2.0-dev.5 — Start from a text file (local development preview, 2026-12-27)

- Use the paperclip to preview a local UTF-8 text or Markdown file up to 24 KiB. Only submission shares the displayed snapshot and the current request with Codex. The app keeps the original available and saves generated text separately.
- Read on a worker with a five-second deadline. Suppress cancelled and late results. Keep paths and document text out of the menu.
- Avoid an invalid scroll frame as the panel expands from an empty task. Test compact layouts and preserve the document through resizing.
- See [source preview and export checks](docs/validation/CODEX_SOURCE_20261227.md). No change to stable installation or permissions.

## 1.2.0-dev.4 — Draft revisions and planner cleanup (local development preview, 2026-12-27)

- Revise a selected draft with a follow-up request. Only the selected text and that instruction are supplied as revision input. Keep up to 20 versions in memory, choose an earlier version and save it independently. A stopped or invalid revision leaves the source available.
- Keep the version picker and submission notice visible at narrow widths. Preserve uncertain first-click receipts in the menu.
- On quit, decline new planning and allow the disposable planner to clean up during AppKit's modal loop. A 2.5-second limit can still leave cleanup unconfirmed. No change to AX worker or target handling.
- See [validation, test boundaries and reproduction](docs/validation/CODEX_REVISIONS_20261227.md).


## 1.2.0-dev.3 — Background task feedback (local development preview, 2026-12-27)

- Follow planning, draft stages, approval time and execution in the menu bar. Click the summary to reopen the panel. Hidden results stay marked until viewed. The summary contains local status and counts only.
- Optionally enable Control-Shift-period for this launch. The preview requests the shortcut only while a task is active and releases it on completion or stop. A conflict leaves the menu and panel actions available.
- Run `bash scripts/test-codex-flow.sh` for offline checks of cancellation, delayed replies, target changes, rejected plans, hidden results and controller lifetime. See [validation and limits](docs/validation/CODEX_ACTIVITY_20261227.md).


## 1.2.0-dev.2 — Codex tasks (local development preview, 2026-12-27)

- Reuse the signed-in Codex CLI bundled with ChatGPT on Mac. Type a goal or arm a single submission with the waveform and use Mac Dictation. Confirmed text ending with the displayed phrase can submit once. No microphone or global input listener is added.
- Plan and write a text draft in two stages or run a practice counter plan. A selected Mac window exposes up to eight button titles to the planner. Check all proposed clicks before a single approval. Up to six steps use the original AX matches and existing scope checks.
- Hide and reopen a running task. Follow progress and stop from the menu or the panel. Keep the acknowledged count on partial stop. A cancellation request cannot undo a dispatched action. The standalone preview includes a read-only permission menu.
- [Try the preview](docs/AGENT_QUICKSTART.md) and see [the validation record](docs/validation/CODEX_TASKS_20261227.md). The installation guide still targets v1.1.7.

## 1.2.0-dev.1 — Quick Actions and OCR fixes (unreleased, 2026-12-26)

Local development starts from `main` at `61df530`. The [installation guide](README.md#quick-start) still targets [v1.1.7](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.7).

- [Build the separate preview](scripts/build_quick_preview.sh) to try `XYZLCU Quick.app` with its bundled core. Practice locally or choose a visible window, preview a control and confirm each press. In the panel, optional OCR only highlights text. Esc stops later steps and cannot undo a dispatched press.
- MCP `locate` can list buttons or highlight an exact AX label in a specific `window_id`. After approval, pass the returned `match` to `locate_click` as `expect_match` for a fresh AXPress check. Verify the effect independently and never replay an uncertain click.
- `checked-click` now requires a full label match. Snapping refuses duplicate matches. An incomplete AX search or a role constraint blocks OCR fallback.
- Invalid regions and failed crops return `OCR_INVALID_REGION`. Vision uses the remaining command time and discards late results. Cancellation is best effort. Capture keeps its own wait. Successful OCR responses can report separate capture, preparation and recognition times in `timingMs`.

See [Quick Actions validation and limits](docs/validation/QUICK_ACTIONS_20261226.md) and the [isolated Vision checks](codex.md#ocr-20261226).

## 1.1.7 — legacy cleanup for old versions and leftovers (2026-12-25)

- `xyzlcu cache status` / `xyzlcu cache clean [--dry-run]` also report and remove legacy XYZLCU leftovers by default (`--no-legacy` opts out): `~/.local/bin/macctl`, versioned `xyzlcu-<version>` and `xyzlcu-core-<version>` binaries, `~/.local/lib/xyzlcu/*` (removing the directory once empty), `saved-*` and other stale entries in `~/.local/bin/.xyzlcu-install`, `/Applications/XYZLCU Agent.app`, non-socket `/tmp/xyzlcu-*` temp files, and old scratch screenshots, image/HTML/text dumps, `rb.sh` and `qa-*` binaries directly under `~/.xyzlcu`. JSON adds `legacyIncluded`, `legacyFiles`, `legacyBytes`, `legacyPaths`, `removedLegacy`, `removedLegacyFiles` and `legacyFreedBytes`.
- Never removed: `~/.local/bin/xyzlcu`, `~/.local/bin/xyzlcu-core`, `.xyzlcu-install/active`, `previous` and entries referenced by them, `.stage-*` installer directories, `/Applications/XYZLCU.app`, sockets, `*.lock` files, `/tmp/xyzlcu-upgrade-*`, and runtime state (`agent-control.json`, sessions, transactions, scheduler history). Symbolic links are removed as links, never followed.
- The menu-bar `清理缓存` size and action include legacy leftovers. `install.sh`, and therefore `xyzlcu upgrade`, runs `xyzlcu cache clean` after installing (`XYZLCU_SKIP_LEGACY_CLEANUP=1` skips it).
- `xyzlcu cache` in the core now imports `IdentityProof` explicitly so `swift test` builds the executable target.

## 1.1.6 — cache cleanup, latency log rotation and lower menu-bar idle CPU (2026-12-25)

- Add `xyzlcu cache` / `xyzlcu cache status` and `xyzlcu cache clean [--dry-run]`. Status reports cleanable cache categories (`store_shots`, `shots`, `captures`, `tmp`, `cache`, rotated `latency.jsonl.*` backups, and the excess of an oversized `latency.jsonl`) with file counts and bytes. Clean removes those caches and trims `latency.jsonl` to its newest 1,000 samples, returning `ok`, `removedFiles`, `freedBytes`, `latencyLinesBefore`, `latencyLinesAfter` and `dryRun`. Runtime state and configuration (`agent-control.json`, sockets, locks, `update-status.json`, scope/guide/speed settings, sessions) are never deleted, and symbolic links are not followed.
- `latency.jsonl` is appended with `O_APPEND` under an exclusive lock and, once it exceeds 512 KB`, atomically trimmed to the newest 1,000 samples, so it no longer grows without bound.
- Menu-bar idle CPU: the latency summary is cached by `latency.jsonl` modification time and size and, when it changes, only the last 64 KB` of the file is read instead of the whole log. The idle daemon probe (`serve --status`) now runs every 10 s instead of every 5 s, and still runs immediately when the menu opens.
- Add `清理缓存` / `Clean Cache` to the `守护进程与更新` submenu. The label shows the cleanable size measured when the menu opens, runs `xyzlcu cache clean` in the background (falling back to the same policy in-process), then shows the freed size. Localized in all 12 languages.
- Correct the README note that described the bundled `XYZLCU.app` as ad-hoc signed; release builds are signed with the official Developer ID.

## 1.1.5 — compact menu-bar dropdown redesign (2026-12-25)

- Redesign the `XYZLCU.app` menu-bar dropdown into a compact native layout, about 40% shorter, with no features removed. Top-level order: status header, update banner (only when a newer release is available), telemetry card, speed tier, quick control bar, the `Guide 只读模式` and `允许剪贴板读写` toggles, the `控制与策略`, `守护进程与更新` and `语言` submenus, then `就绪检查…`, `重启应用` and `退出 XYZLCU`.
- Header (`StatusHeaderView`): 32×32 pt app icon; bold `XYZLCU` title with the monospaced version capsule on the first row and a higher-contrast subtitle underneath; the two stacked badges (daemon state and session mode) are merged into one unified high-contrast status pill such as `● 运行中 · 开放`, green while running and open, amber/red/gray for restarting, takeover, confirmation, denied, stopped or pending states.
- Replace the four raw status lines with `TelemetryCardView`, a rounded translucent card with a hairline border: mode · app scope · clipboard state on row one; dispatch state with a colored dot on the left and monospaced p50/p95 latency on the right of row two.
- Speed tier (`SpeedSegmentView`): the `速度档位` title and the active tier hint share one line above the five-tier segmented control.
- Add `QuickControlBarView`, a side-by-side two-button bar: `人工接管` normally, `恢复派发` when paused, denied, stopped, taken over or loop-tripped; `紧急停止`, or `重置接管 / 循环熔断` when stopped or loop-tripped. Each button runs the existing control action and closes the menu.
- Move `允许下一次`, `拒绝后续`, `恢复派发` and `重置接管 / 循环熔断` into the `控制与策略` submenu, and `自动保活`, `重启守护进程 ⌘R`, `检查更新…` and `自动检查更新` into the `守护进程与更新` submenu. New submenu titles are localized in all 12 languages.
- Rasterize the vector menu-bar logo into 1x and 2x bitmap representations so the status item displays reliably.
- `XYZLCU.app --selftest` now verifies the unified header pill, 32 pt icon, telemetry card, same-line speed title, quick control bar states, menu structure, submenu contents, reachable actions and layout in all 12 languages.

## 1.1.4 — menu-bar logo and version in the menu header (2026-12-25)

- Replace the plain-text `XYZLCU` menu-bar title with a crisp 18×18 pt vector template logo (`StatusBarLogo`): a rounded macOS window frame with a title-bar divider and three window dots, overlapped at the lower-right by a filled pointer arrow with a knock-out gap. Template rendering adapts automatically to light mode, dark mode, and the highlighted menu-bar state.
- Show state on the logo itself: a small filled square badge at the top-right while Emergency Stop is active, and a small dot badge when a newer GitHub Release is available. The tooltip reads `XYZLCU v<version>` (plus the stopped state or the available version), and the accessibility label is `XYZLCU`.
- Show the colorful `XYZLCU` app icon (28×28 pt) and a monospaced capsule `v<CFBundleShortVersionString>` beside the bold `XYZLCU` title at the top of the menu-bar dropdown, with the status subtitle aligned underneath. The version is read from the bundle at runtime. Layout mirrors correctly in Arabic (RTL) and stays clean in all 12 languages.
- `XYZLCU.app --selftest` now also checks that all three menu-bar logo variants render non-empty template images and that the menu header shows the app logo and the bundle version.

## 1.1.3 — GitHub Release update monitoring and one-click verified upgrade (2026-12-25)

- Add shared update policy and verification engine (`Sources/IdentityProof/UpdatePolicy.swift`): semantic version comparison, GitHub Releases Latest parsing, `~/.xyzlcu/update-status.json` atomic cache, strict SHA-256 verification against `SHA256SUMS`, and Developer ID Application + Team ID (`9GZYHL8TWB`) codesign inspection.
- Add CLI commands `xyzlcu update [--check|--apply]` and `xyzlcu upgrade [--yes] [--force] [--json]` (`Sources/xyzlcu/UpdateCommand.swift`), routed directly to `xyzlcu-core` in `Sources/client/xyzlcu.c` (never through an old daemon): downloads the universal zip and `SHA256SUMS`, verifies SHA-256 and `codesign --verify --deep --strict` + Developer ID Team `9GZYHL8TWB` on `xyzlcu`, `xyzlcu-core`, and `XYZLCU.app` before running `install.sh`, restarts the resident daemon on `~/.xyzlcu/sock` if running, refreshes `~/.xyzlcu/update-status.json`, and cleans up all temporary files. Supports `--archive` / `--checksums` / `--allow-adhoc` and `XYZLCU_UPDATE_*` env overrides for offline testing.
- Add background update monitoring and one-click upgrade to `XYZLCU.app` (`Integrations/AgentControlCenter/UpdateMonitor.swift`): non-blocking auto-check 15 s after launch and every 6 hours (with menu toggle, default ON), prominent menu-bar update banner (`UpdateBannerView`) + status indicator (`XYZLCU ↑`), Software Update row in the Readiness window, detached `POSIX_SPAWN_SETSID` upgrade execution so app self-replacement completes cleanly, and full 12-language localization.
- Add offline unit tests in `Tests/IdentityProofTests/UpdatePolicyTests.swift` covering semver comparison, GitHub release JSON parsing, SHA-256 matching/rejection, Developer ID / Team ID verification, and update cache round-trip.

## 1.1.2 — native app icon and official Developer ID signing (2026-12-24)

- Add the native macOS app icon for `XYZLCU.app`: `Integrations/AgentControlCenter/Resources/AppIcon.icns` (silver-metal design, `Assets/Brand/XYZLCUAppIcon-1024.png` master), referenced by `CFBundleIconFile` = `AppIcon` and bundled by `Integrations/AgentControlCenter/build.sh`.
- Sign `xyzlcu`, `xyzlcu-core`, and `XYZLCU.app` with `Developer ID Application: Dalian Xinyuzhi Software Development Co., Ltd. (9GZYHL8TWB)` plus the hardened runtime and a secure timestamp, so macOS Accessibility and Screen Recording permissions stay stable across upgrades on every Mac.
- `build.sh`, `Integrations/AgentControlCenter/build.sh`, and `scripts/package_release.sh` accept `XYZLCU_SIGN_IDENTITY` / `XYZLCU_AGENT_SIGN_IDENTITY` and automatically detect a valid `Developer ID Application` certificate (`scripts/signing-identity.sh`). Contributors without one fall back to ad-hoc (`build.sh`) or the stable local identity / ad-hoc (`XYZLCU.app`); `XYZLCU_AGENT_ADHOC=1` and the new `XYZLCU_RELEASE_ADHOC=1` still force ad-hoc.
- Fix the macOS bash 3.2 `SIGN_ARGS[@]: unbound variable` error in `Integrations/AgentControlCenter/build.sh` when an explicit signing identity is passed.
- The `XYZLCU.app` Readiness UI "Signing identity" row reports a Developer ID signature as stable (pass), and `xyzlcu doctor --mcp` names the Developer ID Application signature and team in the binary layer.
- `scripts/verify_release_archive.py` accepts Developer ID Application signatures (recording `signature: "developer-id"`, `authority`, and `team_identifier`) and ad-hoc contributor archives, requires the same signature type on all three components, and verifies `XYZLCU.app/Contents/Resources/AppIcon.icns`.

## 1.1.1 — complete release package with the menu-bar app (2026-12-24)

- Bundle the full universal (`arm64` + `x86_64`) menu-bar app `XYZLCU.app` in every GitHub Release archive `xyzlcu-vX.Y.Z-macos-universal.zip`, alongside `xyzlcu` and `xyzlcu-core`. The bundled app is ad-hoc signed (`codesign --force --deep --sign -`, identifier `com.xyztech.xyzlcu.agent.control`) so it verifies on any Mac; local installs on a development Mac keep `XYZLCU_AGENT_STABLE=1`. `Integrations/AgentControlCenter/build.sh` accepts `XYZLCU_AGENT_ADHOC=1` for this release signing only.
- Add `install.sh` (repository root, bundled in the release ZIP): installs `~/.local/bin/xyzlcu` + `xyzlcu-core` through `install_pair.py`, quits a running `XYZLCU.app` / legacy `XYZLCU Agent.app`, installs `/Applications/XYZLCU.app`, removes `/Applications/XYZLCU Agent.app`, clears the quarantine attribute, and launches the menu-bar app. No Swift/Xcode build is needed on the target Mac.
- Add `scripts/package_release.sh` to build the complete universal archive, `BUILD_MANIFEST.json` (schema 2, with per-file `XYZLCU.app` digests), and `SHA256SUMS`.
- `scripts/verify_release_archive.py` now requires the bundled `XYZLCU.app` and `install.sh`: universal app binary, `Info.plist` bundle identifier `com.xyztech.xyzlcu.agent.control`, `CFBundleName` / `CFBundleDisplayName` `XYZLCU`, version matching the release, all 12 `.lproj` localizations matching the release commit, ad-hoc signature, and `codesign --verify --deep --strict`.
- All 12 READMEs document that the release ZIP is the complete package and installs the top menu-bar app out of the box.
- Rename the menu-bar app bundle from `XYZLCU Agent.app` to `XYZLCU.app` (`/Applications/XYZLCU.app`). `CFBundleName` / `CFBundleDisplayName` now read `XYZLCU`. The bundle identifier stays `com.xyztech.xyzlcu.agent.control` and the stable local signing identity is unchanged, so existing Accessibility and Screen Recording grants remain valid. Install instructions remove a leftover legacy `/Applications/XYZLCU Agent.app`.

## 1.1.0 — `hyper` speed, live stream, checked clicks, and Skydive-parity controls (2026-12-24)

### `hyper` speed, live stream, checked clicks, and `xyzlcu live` (PR #7)

- Add speed tier `hyper` above `instant` (`normal` / `fast` / `turbo` / `instant` / `hyper`): zero artificial waits, coalesced type chunks, skipped overlay animation, CLI `--speed hyper` / `speed set|get` / `status` / `doctor --mcp`, MCP `speed`, daemon `__status`, and the Agent menu-bar switch in all 12 languages (中文「超瞬」).
- Add a resident in-memory frame stream (`xyzlcu stream start|stop|status|frame`, MCP `live_stream_*` / `live_latest_frame`) with 2–10 Hz ScreenCaptureKit capture, perceptual skip of identical frames, JPEG encoding in RAM, and a thread-safe ring buffer.
- Add AX-checked clicks (`checked-click`, `click --verify-target`, MCP `checked_click`) that hit-test the labelled control and snap within `--max-drift-pt` when a vision coordinate drifted.
- Add `xyzlcu live` for OpenAI Realtime and Gemini Live bridges: stream frames, optional audio chunks, hyper-mode daemon actions, mouse / double-Esc abort, and a sensitive-action confirmation hook. API keys stay in environment variables. See [docs/LIVE_MODE.md](docs/LIVE_MODE.md).
- Expand the MCP catalog to 44 tools.
- Fix the 12-language switcher in all 12 READMEs (`README.md`, `README.zh-CN.md`, and `docs/i18n/README.<lang>.md`) by replacing Markdown links inside `<p align="center">` with HTML `<a>` links.
- macOS fixes: `LiveStreamRuntime.swift` macOS 14 availability guard, Dock-minimized thumbnail filtering, refreshed live window bounds for `click`, `checked-click`, and `locate` after `--unminimize-restore`, and the `selftest.sh` read-only MCP annotation set.

### Live-benchmark fixes and Skydive parity (PR #6)

- Fix background `click --background` selector resolution: `--role` / `--title` / `--id` / `--ref` now resolve clickable AX elements (compact roles such as `Button` included) and no longer go through the editable-field lookup that returned `找不到要输入的元素`. `AXPress` is preferred; background coordinate fallback stays available when `AXPress` is unsupported.
- Fix focus sessions so `--unminimize-restore` can restore a Dock-minimized focused window, run the action, and re-minimize. Without the flag, minimized windows still refuse with `FOCUS_TARGET_UNAVAILABLE`.
- Fix `--assert-no-contention` false positives: user pointer drift during a background command with `globalEventsPosted == 0` is classified as `userPointer` and does not fail the assertion. XYZLCU global events, shared-cursor moves, and foreground steals still fail.
- Fix `ocr --private` fidelity: native window capture, no downscaled live-frame reuse, 1× upscale, and edge padding so the last line matches regular window OCR while remaining window-private.
- Add local `plan` / MCP `run_plan` with `wait_for_text`, `wait_for_element`, `wait_for_window`, `assert_text`, and `assert_element`.
- Add optional `--lane` / MCP `lane` so concurrent agents can bind different windows; the default lane keeps the previous lock file. Two lanes cannot own the same window.
- Add `locate` / `locate-click` (AX then OCR) and background `drag` / `stroke --points`.
- Add `scripts/benchmark.sh` for structured JSON + Markdown timings.
- macOS verification on the release source: native `swift test`, universal build, `unit_test.sh`, `selftest.sh`, and live `benchmark.sh`.

## 1.0.1 — redesigned Readiness UI, 12-language i18n, and MCP doctor fix (2026-12-24)

- Redesign `XYZLCU.app` first-launch Readiness UI with native macOS cards, one-click Accessibility & Screen Recording guidance + Finder reveal + 1.5 s automatic permission polling + Screen Recording relaunch button, inline emergency-stop resume, and one-click Codex MCP registration with config backup & JSON copy.
- Add full 12-language localization (`en`, `zh-Hans`, `zh-Hant`, `ja`, `ko`, `de`, `fr`, `es`, `pt-BR`, `it`, `ru`, `ar` with complete RTL mirroring) via `L10n.swift` and 12 `.lproj` bundles (146 strings each), plus an instant menu-bar Language switcher and RTL/long-string UI polish.
- Fix `xyzlcu doctor --mcp` registration check and plugin-cache scanning: skip `node_modules` and `.git` directories, and ensure a registered primary client config is never downgraded to `warn` by plugin-cache scan caps.
- Overhaul `README.md` UI with `v1.0.1` Readiness screenshots, 12-language README switcher (`README.md`, `README.zh-CN.md`, and `docs/i18n/README.<lang>.md`), and refreshed documentation.

## 1.0.0 — first stable release (2026-12-24)

- Promote the 0.15.1 / 0.15.2 / 0.15.3 development line (PR #3, #4, #5) to 1.0.0: highlighted cursor and mini-mouse click overlays, Wi-Fi scroll waves, near-input mini keyboard and per-app cursor/keyboard clones; speed profiles `safe` / `normal` / `fast` / `instant`, resident daemon and `batch`; background `type` / `key` / `click` / `scroll`; capture-invisible overlays, takeover abort, double-Esc halt, loop breaker, latency telemetry, `screenshot --private`, Guide read-only mode, session-scope allowlist and clipboard guard; on-device Apple Vision OCR; optional DOM bridge; redesigned `XYZLCU.app`; unified `mobile` control.
- macOS verification on the release source: 370 XCTest, `unit_test.sh`, `selftest.sh`.

## 0.15.3-dev.1 — background control, Vision OCR, DOM bridge, Agent safety UI, mobile (development only)

- Extend non-foreground control to `key --background`, selector-based background click (`AXPress` / `AXShowMenu` / `AXConfirm`), and background scroll. Dock-minimized windows stay refused unless `--unminimize-restore` temporarily restores, acts, and re-minimizes.
- Add on-device `xyzlcu ocr` via `VNRecognizeTextRequest` with `zh-Hans` + `en-US`, confidence, and window/global boxes. `find --ocr` / `click --ocr` fall back only to a unique hit. Screenshots stay on-device.
- Add opt-in `xyzlcu dom` for loopback Chrome/Electron CDP and explicitly enabled Safari JavaScript. Guide mode keeps read-only subcommands; session-scope still applies; `eval` needs `--allow-eval`.
- Surface Guide mode, session-scope/clipboard guards, takeover/loop-breaker status, and latency p50/p95 in the Agent menu-bar control center without truncating the existing status pills.
- Add unified `xyzlcu mobile` builders for `simctl` and `adb`. Public simctl has no HID input verbs, so iOS tap/swipe/type/key refuse unless optional `idb` is enabled.
- Linux Foundation policy tests passed. Live AX, Vision, CDP, Safari, Agent UI, and device control remain for Mac acceptance. [Notes](docs/BREAKTHROUGH_UPGRADE_0.15.3.md).

## 0.15.2-dev.1 — absorbed upgrade: overlays, takeover guards, latency, private capture (development only)

- Speed up the `instant` profile: click/key hold 1 ms, double-click gap 3 ms, drag step 0 ms, and a shorter cursor-travel animation. Hover and step delay stay 0. Explicit `--hold` / `--delay` still override.

- Hide cursor/keyboard clones, target marks, and the focus border from screenshots by default (`sharingType = .none`) and exclude those helper apps from ScreenCaptureKit display/region filters; `XYZLCU_OVERLAY_IN_CAPTURE=1` keeps them visible for debug captures.
- Add physical mouse-override abort (>30 px) only after a foreground command moved the shared pointer, plus daemon double-Esc halt and duplicate click/type loop breaking. Background sessions keep working while the user moves the mouse. Already dispatched actions are not undone or replayed.
- Record six-stage latency (`observe`, `transport`, `dispatch`, `appResponse`, `verify`, `total`) and print tables with `xyzlcu bench` and `xyzlcu replay --timing`. Event-stream replay is unchanged.
- Add `screenshot --private`, `XYZLCU_MODE=guide`, optional `session-scope` allowlist/clipboard guard, public PID event target stamps, and hybrid-route policy that keeps named sessions AX-only.
- Linux Foundation policy tests passed. macOS overlay pixels, Escape tap, and private-capture masking remain for owner acceptance. [Notes](docs/ABSORBED_UPGRADE.md) · [Validation](docs/validation/ABSORBED_UPGRADE_0.15.2_DEV1.md).

## 0.15.1-dev.1 — Agent control center, dry-run/guide, compact `#N` contract (development only)

- Add a separately signed development menu-bar Agent app with session/window/action/result status, Allow/Deny/Take over/Emergency stop, double-Esc halt, and bilingual first-launch readiness backed by `doctor --mcp`.
- Add dry-run preview and guide/point-only modes that re-check compact `#N` identity and highlight the target without mutating it.
- Publish structured observe `elements` and `act` with pre-action role/bounds/pid/window re-check plus read-back. Existing CLI/MCP commands remain compatible.
- Add `scripts/local-identity.sh` so local rebuilds can keep a stable signing identity. Not a Developer ID, notarization, or production Agent acceptance. Linux policy checks passed; macOS UI/AX verification remains for the owner. [Notes](docs/validation/AGENT_CONTROL_CENTER_0.15.1_DEV1.md).

## 0.15.0 — published opt-in preview (2026-12-15)

- Numeric version preview, 228 XCTest, 110 selftests, 68 assertions, 25 transport checks, paired installer and universal archive verification passed. Published assets re-downloaded and verified. Not stable; independent Agent and Safari Lab excluded, actual authorization/production IPC remain open. [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.15.0) · [Evidence](docs/validation/RELEASE_0.15.0_20261215.md).

## 0.15.0-dev.1 — A06 once-only diagnostic receipt consumption (development only)

- Add a single-flight client receipt ledger and disposable independent process fixture. 228 XCTest, 8 new ledger cases, 4 cross-process cases and Swift 6 dual-architecture type checks passed. Synthetic endpoint identity only; authenticated production transport and actual publication remain open. [Evidence](docs/validation/AGENT_IPC_RECEIPT_A06_20261215.md).

## 0.15.0-dev.1 — A06 local diagnostic framing (development only)

- Add bounded socket framing, monotonic transport deadline and exact-request admission receipt. 220 XCTest including 10 new socketpair/receipt tests; Swift 6 dual-architecture type checks passed. Cross-process authentication, publication and production routing remain open. [Evidence](docs/validation/AGENT_IPC_TRANSPORT_A06_20261215.md).

## 0.15.0-dev.1 — A06 IPC admission model (development only)

- Add a strict bounded diagnostic-only admission model, connection/endpoint fact binding, local scope, monotonic expiry, terminal revocation/disconnect and bounded replay history. 210 XCTest (12 new) and Swift 6 dual-architecture type checks passed. No live transport, real authentication, GUI execution, production installation or release. [Evidence](docs/validation/AGENT_IPC_ADMISSION_A06_20261214.md).

## 0.15.0-dev.1 — A05 capture permission guard (development only)

- Remove the positive Screen Recording permission cache; refuse invalidated capture requests and clear retained stream/content/diff state on observed denial. Fresh preflight before acquisition and publication, without permission prompting. 198 XCTest, 110 core selftests, 68 protocol assertions, 25 transport checks, universal build and strict local signatures passed. Real OS revocation and independent Agent authorization remain open. [Evidence](docs/validation/CORE_CAPTURE_PERMISSION_A05_20261214.md).

## 0.14.3 — integrated distribution candidate

- Version-only rebuild of unified RC9; 192 XCTest, 110 selftests, 68 assertions, 25 transport checks, installer regression and universal ad-hoc signatures verified. No Safari functional fix or stable promotion. [Acceptance](docs/validation/RELEASE_0.14.3.md).

## 0.14.2-rc.9 / Lab 0.1.10 — unified pre-release (2026-12-09)

- Published RC9 at 2026-12-09T15:15:11Z; actual downloaded assets verified, stable 0.14.1 unchanged. [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.9).
- Merge M4 and M6-1 into the RC8 UI baseline; retain both histories. Exact AX readback and press capability, bounded binding/metadata receipt journal and optional native mirror, monotonic native dispatch policy. Preserve loopback-only nativeMessaging permissions; storage.session variant superseded by IndexedDB.
- Fix direct universal build's conditional IdentityProof import; verify both versions, 192 XCTest, 110 selftests, 25 transport, 38 scheduler and isolated installation. Focus 18 pass/1 skip; native AX multiline failures retained. Lab unsigned; 74 UI, 48 routing, 43 contract, 20 delivery and remaining fixtures passed. See [integrated acceptance](docs/validation/UNIFIED_RC9_20261209.md).

## Safari Lab 0.1.9 — M4 signed mirror validation follow-up

- Isolated Apple Development signed Debug build passed both signatures, exact shared group entitlements, loopback scope, and actual signed host missing-UUID lookup. Xcode registered 1.1.9 alongside 1.1.7; official identifier-only state recovered from unknown to enabled. Live browser identity/binding and publication remain open. No stable release or core replacement. [Evidence](docs/validation/SAFARI_WEB_ENGINE_0.1.9_M4_SIGNED_MIRROR_20261209.md).

## Safari Lab 0.1.9 — optional native receipt mirror (unpublished)

- Mirror only committed terminal journal metadata to an explicitly configured dedicated app group; immutable retained UUID receipts, bounded atomic store and no-dispatch native historical query.
- 254 aggregate checks passed; default unsigned build and disabled-state query verified. Optional group configuration tested only in generated project copies; no signed opt-in, installation or live Safari mutation. [Evidence](docs/validation/SAFARI_WEB_ENGINE_0.1.9_M4_RECEIPT_MIRROR_20261209.md).

## Safari Lab 0.1.8 — local M4 native contract candidate (unpublished)

- Exact native request schema and bounded Unicode validation, normalized validated payload and read-only validation command. Typed correlated transport receipts distinguish pre-dispatch refusal and uncertain delivery; never claim DOM success.
- 224 aggregate contract/routing/policy/owned WebKit/UI checks passed; independent unsigned Swift 6 arm64 build and actual validation-only CLI passed. No permission change, installation or live Safari write. [Evidence](docs/validation/SAFARI_WEB_ENGINE_0.1.8_M4_NATIVE_CONTRACT_20261209.md).


## Local M4 scoped AXPress capability candidate — 2026-12-09

- Preserve successful absence, provider failure and malformed action/enabled samples separately; add point-in-time capability evidence without changing scoped press ordinals. Require explicitly enabled advertised AXPress for named dispatch and revalidate named workers.
- 192 XCTest; Debug/Release capability fixture 9/9 each, bounded press 8/8 and deep search 9/9, arm64 Release and selftest passed.
- Actual Safari toolbar read-only sample advertises customization actions but no AXPress. Separate signed Lab 0.1.7 is registered and user-enabled; live hidden-page acceptance remains open. No new core install or capability bypass. [Evidence](docs/validation/M4_AX_PRESS_CAPABILITY_20261209.md).

## Safari Lab 0.1.7 — local M4 binding lifecycle candidate (unpublished)

- Reproduced stalled binding; add monotonic overall deadline, strict target schema and exact-token bounded revocation. Late replies cannot publish a stale local route or revoke a newer token.
- 9 binding, 40 routing, 9 journal policy, 15 actual IndexedDB, 34 owned DOM and 74 packaged UI checks passed. Unsigned build; no installation or live Safari proof. [Evidence](docs/validation/SAFARI_WEB_ENGINE_0.1.7_M4_BINDING_20261209.md).


## Safari Lab 0.1.6 — local M4 receipt lifecycle candidate (unpublished, 2026-12-09)

- Atomic bounded metadata journal, strict receipt schema, context and in-flight status, no replay/authority recovery. Prepare before dispatch; revalidate exact route; historical prepared records are uncertain. No new permissions.
- Caller-side bounded observation, late replies cannot upgrade uncertain results. Storage failure stops new dispatch or marks completion uncertain.
- Routing 40/40, journal policy 9/9, real disposable WebKit IndexedDB/reload 15/15, existing WebKit 32/32, packaged UI 72/72 and unsigned arm64 Debug build passed. Real Safari extension-origin persistence and native AX multiline remain unverified/failed respectively. [Evidence](docs/validation/SAFARI_WEB_ENGINE_0.1.6_M4_RECEIPTS_20261209.md).


## Local M4 AX verification branch — 2026-12-09 (unpublished)

- Preserve fail-closed ownership and search budget checks while reporting the specific PID or selected-window proof failure.
- Compare named text in exact UTF-16, avoid redundant whole-field writes, require three matching samples, detect transient rollback or unavailable readback and recheck scope around the insertion caret.
- 187 XCTest, arm64 Release build, native text 8/8 and bounded deep search 9/9 in both Debug and Release; both independent WebKit multiline gates still fail with zero DOM input events. No installation or permission expansion. [Evidence](docs/validation/M4_AX_VERIFICATION_20261209.md).

## 0.14.2-rc.8 / Safari Lab 0.1.5 — UI candidate (2026-12-09, not published)

- Redesign the nonactivating focus border with layered contrast and violet/cyan motion; preserve window ownership, clipping and input passthrough. 181 XCTest, 20 native focus checks, 110 selftests, 68 protocol assertions and 25 transport checks passed; universal Release verified.
- Rebuild the independent popup and bilingual host: light/dark adaptive cards, distinct point-in-time state summaries, original controls and exact JSON, bounded UI wait and no automatic replay. Final unsigned Swift 6 build and 64 actual WebKit interface checks passed; prior routing 31/31, WebKit 32/32 and state policy 8/8 preserved.
- No native AX multiline or hidden-tab receipt fix, production permission expansion, signed installation, stable promotion or new GitHub release. [Actual UI screenshots and validation](docs/validation/UI_REFRESH_20261209.md).

## Stable release readiness review — 2026-12-09 (documentation and verification; no new release)

- Re-downloaded published RC7, matched GitHub asset digests, verified manifest, exact source files, both architectures and strict ad-hoc signatures; all ten malformed archive cases rejected. Main CLI sources still match the RC7 tag.
- Record actual authorized visible-tab Lab replacement and readback, hidden-tab page mutation/isolation with missing extension receipt, and remaining stable gates. Keep 0.14.1 as Latest; RC7 remains opt-in pre-release. [Stable readiness and publication checklist](docs/validation/STABLE_RELEASE_READINESS_20261209.md).

## Safari Web Engine Lab 0.1.4 — development candidate (2026-12-09)

- Separate native port diagnostic connection and UUID-only probe; strict envelope/binding checks and uncertain late replies. Exact multiline LF validation and synchronous DOM replacement protection; no additional site permission or automatic replay.
- Actual RC7 AX multiline failures reproduced. 31 routing, 32 hidden WebKit, 8 state-policy checks, signed development build and archive passed. Four enabled-state reads and one delivery-only callback were initially observed. Subsequent authorized real Safari selected-tab nonce/write/readback passed; hidden-tab mutation and decoy isolation passed page evidence, but extension receipt and separate readback remain outstanding. [Evidence](docs/validation/SAFARI_WEB_ENGINE_0.1.4_20261209.md).

## 0.14.2-rc.7 (published pre-release, 2026-12-09)

- Validate checkpoint append and state transitions against both snapshots; reject unknown IDs, invalid edits, terminal requeue, record removal/reordering and digest changes. Store independently validates successor; service fails closed on refused edits. Schema 1 and explicit recovery unchanged.
- 181 XCTest, Debug and Release scheduler 38/38 each, universal build, 110 core checks, 68 protocol assertions, 25 transport checks, backup and isolated installer regression passed. [RC7 acceptance](docs/validation/RELEASE_0.14.2_RC7.md).

## 0.14.2-rc.6 (published pre-release, 2026-12-09)

- Require bounded complete panel/selection array observations; refuse unknown closure evidence, compare selection count and identity from one sample and revalidate regular-file path and enabled action before confirmation.
- Preserve deadline/scope error codes after dispatch and mark uncertain outcomes; explicit acceptanceVerified=false on confirmation receipts. No replay or input fallback.
- 177 XCTest, Debug/Release ListView 15/15 each, universal Release, 110 core checks, 68 structured assertions, 25 transport checks and disposable backup passed. Required ColumnView gate correctly refused the available ListView. See [RC6 evidence](docs/validation/RELEASE_0.14.2_RC6.md). Source acceptance preceded publication; no installed upgrade. Subsequently verified the downloaded pre-release, 10 malformed-archive checks and isolated installer regression; see [distribution verification](docs/validation/RELEASE_0.14.2_RC6_DISTRIBUTION.md).

## Main candidate baseline consolidation — 2026-12-09 (documentation and verification; no new release)

- Unify the core RC1–RC5 history and independent Safari Lab 0.1.0–0.1.3 evidence in the [candidate index](docs/RELEASE_CANDIDATES.md). RC5 was published as a pre-release on 2026-12-09; stable 0.14.1 remains unchanged.
- Verify the downloaded RC5 archive checksum and both universal signatures, rebuild main in an isolated directory, and add a read-only version/ancestry verifier. No production installation, tag replacement or claim of live Safari acceptance.

## Safari Web Engine Lab 0.1.3 (unreleased)

- Add bounded read-only retry for SFErrorNoExtensionFound and fresh browser-to-native bundle-version challenge before explicit loopback binding.
- Policy 8/8, routing 21/21, hidden WebKit 27/27, signed native 1.1.3 rebuild passed. Live state 7/12 enabled, 5 unknown; duplicate registration and live transport remain unresolved. No production access or mutation replay.

## Safari Web Engine Lab 0.1.2 (unreleased)

- Derive and verify native bundle versions from manifest; expose read-only Safari state error domain/code and actual host version.
- Signed in-place rebuild, 27/27 hidden WebKit and 16/16 mocked routing checks passed. Official state remained intermittent; stale registration was not removed and live transport is unverified.

## Safari Web Engine Lab 0.1.1 (unreleased)

- Add read-only verifyText and bounded post-replacement stability observations. Detect delayed rollback and replaced DOM identity without another write.
- Hidden WebKit 27/27, mocked routing 16/16, signed and unsigned development builds passed. Scope remains loopback-only; live Safari acceptance pending.

## Background web-text diagnostic (included in RC5, test only)

- Add independently launched direct AXValue multiline regression with DOM readback. Both direct AXValue and AXSelectedText acceptance failed on rc.5; no runtime changes or installation.

## 0.14.2-rc.5 main integration (subsequently published as pre-release on 2026-12-09)

- Merge scheduler RC4, MCP doctor, Safari lab, and M62 file-panel histories. Preserve bounded traversal, cooperative deadlines, native ownership and separate destination verification.
- Fix MCP doctor Swift argument label and response-fixture indices; 175 XCTest passed, universal build and targeted protocol/native fixtures passed.
- Preserve stable release 0.14.1 and tagged RC4. Integrated ColumnView, real Safari and complete release acceptance remain outstanding. See docs/validation/MAIN_INTEGRATION_20261208.md.

## Safari Web Engine Lab — approved brand icon checkpoint (unreleased)

- Add verified 64px transparent approved source, smaller extension icons, native host icon catalog and host page artwork. Actual signed Safari Settings list and detail appearance verified, enabled state unchanged. Full-resolution master transfer remains pending; stable CLI unchanged.


## Safari Web Engine Lab — explicit setup entry (unreleased)

- Add a one-time public SafariServices settings-presentation command, with argument guard and separate state readback.
- Signed M6 build and disabled-state regression passed. Safari settings displayed the exact lab extension; it remained disabled. No automatic permission change or actual web edit.


## Safari Web Engine Lab — signed development checkpoint (unreleased)

- Add optional local Apple Development signing and official read-only extension state command.
- Fix Storyboard-dependent command launch and observed Swift 6 callback executor assertion using the official async state API.
- Signed hardened sandboxed M6 build and disabled-state checks passed; 18/18 real WebKit and 14/14 mocked routing checks repeated successfully.
- User enablement and live Safari acceptance still pending. No stable XYZLCU upgrade.


## Safari Web Engine Lab 0.1.0 (unreleased, separate development integration)

- Add loopback-only Safari Web Extension prototype, explicit document binding, text replacement with stale-value and exact readback checks, and native containing-app command dispatch.
- Add real hidden WKWebView tests (18/18), mocked background routing tests (14/14), and reproducible unsigned Swift 6 arm64 Xcode build.
- Live Safari transport, signed installation, user permission, real inactive-tab behavior and production site integration remain unverified. No stable upgrade or actual store upload.


## 0.14.2-dev.1 (unreleased development branch)

- Add explicit attached ColumnView inspection and exact-path selection with independent readback after AX provider errors.
- Avoid repeated fixed-control discovery through file-row trees; keep scope, transaction and confirmation protections.
- Experimental explicit named AX selection-based whole-field replacement, with independent local WebKit test.
- Validation: 158 Swift tests and 11 native column panel checks passed. WebKit multiline write failed (6 passed, 1 failed); real Safari selected the exact screenshot but left confirmation disabled, and no upload was performed. No stable release or installed upgrade.


This release targets **0.14.1** for macOS 13 and later. Earlier entries document behavior and migration history. For installation, checksums and first use, start with the [0.14.1 release notes](docs/RELEASE_NOTES_0.14.1.md) or the [中文入门说明](README.zh-CN.md).

If you are returning from 0.8.x to operate one window, start with the ordinary `windows` and `focus` commands in the [user guide](docs/USER_GUIDE.md). The strict identity protocol and the explicitly selected practical screenshot interface have their own requirements.

## Unreleased

- Add `xyzlcu doctor --mcp`. The report has four layers: the core binary, version, and signature; an MCP stdio child running initialize, ping, and tools/list; one read-only `focus_status` call; and Codex or plugin registration. Exit 1 when the binary, handshake, or read-only call fails. A missing or disabled registration stays visible and still exits 0. The report says that ChatGPT Instant and High chats do not execute local MCP. See [MCP doctor](docs/validation/MCP_DOCTOR.md).

## 0.14.2-rc.4 (pre-release)

- Add owned-fixture mixed AX service soak and launchd AX acceptance harness. Permission skips are not action passes.
- Bound per-batch autoreleasepool; emit bounded metadata-only failure diagnostics, no raw task content or retry.
- Debug: 159 unit, 37 scheduler checks (one skip), 60-second mixed test with 240 AX tasks passed. Prior RC3 mixed read failure retained, exact cause not established. Launchd AX grant still absent in RC3 test; RC4 grant and actual AX not tested.
- Final universal Release: 100 mixed batches, 400 AX tasks, 120.05 s, 1895 status queries; 37 scheduler passes (one skip), 228 core/transport checks, isolated signed-pair upgrade/rollback passed. RC4 Debug launchd AX authorization remains absent. See docs/validation/RELEASE_0.14.2_RC4.md. No stable installation.

### Development history — 0.14.2-rc.3

- Preserve checkpointed waiting metadata on normal lifecycle signals; explicit stop still discards waiting work.
- Add read-only backup verification and recovery guide, without restoring or converting live state.
- Universal candidate: 159 unit tests, 291 GUI passes (7 skips), 228 protocol/core checks; 50-client pressure, isolated signed-pair upgrade/rollback, backup and launchd lifecycle passed. Initial GUI fixture abort retained; scheduler rerun 38/38.
- Status-only 120.18-second soak: 5573 requests, RSS +128 KiB, FD 5 to 5. Background AX, full payload persistence/migration and multi-hour mixed workload outstanding. No stable install.
- See docs/validation/RELEASE_0.14.2_RC3.md.

### Development history — 0.14.2-rc.2

- Add checkpoint-preserving suspend, live Accessibility gates, and explicit failure on checkpoint discard errors.
- Add offline metadata audit and exclusive byte-exact backup with digest manifest and cooperating lock protection.
- Scope autoreleasepool to each service connection. Final Release status-only 60.09-second soak: 2865 requests, RSS +32 KiB, FD 5 to 5.
- Final focused checks: 159 unit, 37 scheduler GUI, 228 protocol/core, backup/installer and actual isolated signed-pair upgrade/rollback passed. Launchd lifecycle passed with permission absent; real launchd AX not verified.
- See docs/validation/RELEASE_0.14.2_RC2.md. No stable release or production install.

### Development history — 0.14.2-rc.1

- Opt-in named queue checkpoint, private atomic metadata snapshots and conservative interrupted-state recovery. Reattach only the exact original plan and pinned binding, restore FIFO, and explicitly resume. No raw payload persistence or replay.
- Refuse invalid checkpoints without overwriting and incompatible stable downgrade while checkpoint files exist.
- Universal candidate built; 159 unit, 292 GUI passes (4 skips), 228 protocol/core/transport checks; 50-client stress and isolated actual old/new pair upgrade/rollback passed.
- Launchd lifecycle passed, AX permission absent in the disposable job. Real launchd AX, full payload persistence/migration and long-duration acceptance outstanding. No stable release or installation.

### Development history — 0.14.2-dev.1

- Add pause, resume, and cancel-queued to the local scheduler service, plus bounded batch-state snapshots. Pausing blocks new admission and dequeue but does not interrupt an already-dequeued batch. Cancelled IDs remain reserved for the service lifetime.
- Protect the default paired install and rollback with the existing service and inherited batch leases; refuse busy or invalid leases without terminating processes.
- Add explicit current-session launchd lifecycle helper with stable-version verification, no automatic login start or restart, process-group preservation, readiness PID matching and Accessibility-at-start diagnostics. Refuse submissions when AX permission was absent at startup. No automatic permission changes.
- Debug: 157 unit tests, 33 scheduler GUI passes and one external pointer skip, 228 protocol/core checks, installer regression passed. Two real disposable launchd lifecycle tests passed from a private non-Documents path, with AX permission absent and submission correctly refused. Two earlier launch attempts from Documents failed to reach socket readiness; cause not conclusively identified. No real AX action via launchd or production registration yet.
- See docs/validation/SCHEDULER_LIFECYCLE.md.

## 0.14.1 — 2026-12-07

- Ship dev.1–3 monitoring, cancellation, archive and local stream scheduling features.
- Add explicit standalone schedule-service on an owned private Unix socket. Same-account clients share a bounded FIFO; one active batch, eight waiting, 128 accepted IDs. Bound each connection's input/output and reject duplicate IDs/overflow. Stop discards waiting batches without forcibly terminating the active batch. No automatic service restart or replay.
- Optional interaction_interval_ms (0…5000, default 0) delays subsequent same-PID dispatch after verified set-text completion. No new click simulation or platform-restriction bypass.
- Include a local Python service client and default-install numeric stable downgrade guard for archived IDs/cancelled records. Existing older binaries cannot enforce this guard.
- Universal ad-hoc signed pair. 157 unit tests, 293 GUI checks across 22 suites with zero skips/failures in final runs, 50 transport/routing, 110 selftest and 68 structured assertions. Actual signed 0.14.0/0.14.1 upgrade/rollback validated in an isolated prefix. Initial test failures retained in the acceptance report.
- Not a launchd-installed service, persistent cross-batch queue, general click pacing or full downgrade migration. See docs/validation/RELEASE_0.14.1.md.

### Development history — 0.14.1-dev.3

- Add explicit local schedule-serve NDJSON supervisor. One active batch, up to eight waiting batches, 128 accepted IDs per stream and a 120-second cooperative queue-age limit. Existing scheduler handles execution; accepted plans stay in memory and require batch_id.
- Snapshot each named binding before acceptance, then verify original focus UUID, PID, window and process birth before execution. No silent rebinding. FIFO across batches; existing DAG and resource policy within a batch. Halt pending work on unsuccessful batch/uncertainty; no replay.
- Reject duplicates within the stream, malformed/oversized frames and queue overflow. Clean EOF drains the accepted queue. Unterminated or oversized input halts pending dispatch. Existing journal deduplication remains authoritative at dispatch.
- Debug: 156 unit, 30 scheduler, 33 named-session, 15 isolated-read, 50 transport/routing, 110 selftest and 68 structured assertions passed, zero failures/skips. No Release rebuild or installation.

### Development history — 0.14.1-dev.2

- Add local schedule-cancel for explicitly journaled batches supporting cancellation. A private control flock serializes the cancellation request with dispatch intent; queued tasks are marked not_started_cancelled, committed intents and active workers are never killed or replayed.
- Add schedule-archive and schedule-archive-history. Move terminal metadata records atomically without overwriting; 128 current and 128 archived records, no automatic deletion. Status and watch locate archived records. The new scheduler checks both directories for duplicate IDs.
- Do not mix old/new scheduler writers: older binaries cannot interpret the new cancellation state or protect archived batch IDs. No downgrade migration or unlimited archive retention.
- Debug: 154 unit, 27 scheduler, 32 named-session (1 external pointer skip), 15 isolated-read, 50 transport/routing, 110 selftest and 68 structured assertions passed. No failures in these runs. No Release build or install.

### Development history — 0.14.1-dev.1

- Add optional scheduler supervisor/worker process-birth metadata with backward-compatible journal decoding. Status reports point-in-time process identity, not responsiveness or outcome proof.
- Add local read-only schedule-watch BATCH_ID --timeout-ms 100...30000; emits changed NDJSON snapshots and stops on a terminal record or cooperative watch deadline. No automatic recovery or replay. Output backpressure and synchronous filesystem reads are not hard-deadline bounded.
- Debug: 153 unit, 24 scheduler GUI, 50 transport/routing, 110 core selftest and 68 structured assertions passed; focus and CLI/MCP policy passed. See docs/validation/SCHEDULER_MONITOR.md.

## 0.14.0 — 2026-12-07

- Release the implemented dev.1–12 bounded discovery, transport/deadline, isolated read and standalone scheduling features.
- Correct stale selftest version assertions and enforce closed MCP schemas for strictly scoped tools. Correct the native test menu layout to include its application menu; exact path, shortcut, duplicate and wide-menu checks passed on the final Release.
- Universal arm64/x86_64 pair, ad-hoc signatures, atomic paired installer and rollback. See docs/validation/RELEASE_0.14.0.md for staged acceptance, initial failures and reruns.
- Resident task service, additional response-aware interaction pacing, general IPC cancellation, Intel hardware runtime and notarized distribution are not included.

### Development history — 0.14.0-dev.12

- Optional batch_id enables a private bounded metadata journal. Existing non-journal plans retain their behavior. Refuse existing batch IDs and a full history before launching any child. Persist dispatch intent before spawn and record subsequent state changes atomically.
- Add local schedule-status, schedule-history and schedule-recover commands. History contains no argv payload, result values or raw output. Status is a recorded snapshot, not proof of process liveness. Recover only after acquiring the existing scheduler lease; queued tasks become not_started_interrupted, running/intent tasks become outcome_uncertain_interrupted. Never replay or terminate workers.
- Validate record schema and states; history is capped at 128 records, without automatic deletion. Atomic rename provides process-crash consistency, not guaranteed power-loss durability.
- Final Debug: 152 unit, 50 transport/routing and 69 GUI checks passed (21 scheduler, 33 named-session, 15 isolated-read), zero failures/skips. Actual disposable supervisor crash retained child lease; recovery refused until child exit, preserved uncertainty, and did not dispatch queued write.
- No automatic resume, persistent scheduling service, system pressure event acceptance, Release rebuild or production install. See docs/validation/SCHEDULER_JOURNAL.md.

### Development history — 0.14.0-dev.11

- Add optional resource_policy adaptive (fixed remains the default). Adaptive mode starts at one slot and cannot exceed the requested 1...4 slot ceiling.
- Sample host CPU ticks at 250 ms intervals and observe DispatchSource memory-pressure events. High CPU (85% or above) and warning pressure restrict admission to one slot; critical pressure pauses admission. Three consecutive healthy CPU samples (60% or below) grow capacity by one. Missing/invalid CPU samples restrict admission conservatively.
- Admission changes do not preempt active workers, release locks, reorder per-PID FIFO, bypass dependencies or trigger retries. Report sampled CPU, observed pressure notification, slot range, adjustment count and approximate backpressure duration.
- Final Debug: 149 unit, 50 transport/routing and 66 GUI checks passed, zero failures/skips. Actual adaptive fixture grew from one to two slots, six CPU samples, 745 ms backpressure, peak two workers. No live OS pressure warning/critical notification observed; those transitions were unit-tested only.
- No OS-level CPU/memory hard quota, persistent scheduler, Release rebuild or production install. See docs/validation/ADAPTIVE_SCHEDULER.md.

### Development history — 0.14.0-dev.10

- Add optional per-task priority (integer 0...9, default 0) and depends_on task IDs. Existing plans retain their order among equally prioritized ready tasks.
- Validate explicit dependencies before dispatch, then validate combined DAG including same-PID FIFO edges after binding. Reject missing/duplicate/self dependencies, malformed priorities and cycles. Never allow priority to reverse a same-PID queue.
- Dispatch only tasks with completed prerequisites. Propagate explicit and implicit failures transitively; include blockedBy IDs. Require verified=true for successful scheduled set-text before releasing downstream tasks. Independent queues may continue.
- Deadline and inherited admission lease semantics unchanged; no replay or forced child termination. A deadline with only pending work returns 75.
- Debug: 146 unit, 50 transport/routing and 63 GUI checks passed (17 scheduler, 32 named-session, 14 isolated-read), 2 external pointer checks skipped, zero failures. Native stalled scheduler case returned at 825.27 ms for an 800 ms budget.
- No persistent scheduler, adaptive slots, durable journal or Release rebuild. See docs/validation/SCHEDULER_DAG.md.

### Development history — 0.14.0-dev.9

- Add standalone local `xyzlcu schedule` consuming a bounded JSON plan on stdin (up to 256 KiB, 32 tasks, 1–4 slots, 100...120000 ms execution budget).
- Validate all existing named focus bindings before launching any task. Pin binding identity and absolute deadline in independent core children, retaining named-session policy and existing session/application transaction gates. FIFO per PID, cross-PID parallel dispatch, conservative blocking of later same-PID tasks after a failed/uncertain result.
- Inherit a single same-user scheduler flock in children. Batch deadline refuses pending tasks and reports running tasks uncertain without signaling them or releasing their app gates. New batches are refused until all remaining children exit. No automatic replay.
- First supported grammar: find, value, selector wait, wait-text and exact-selector set-text with literal delimiter. No async actions, stateful refs, foreground input or general arbitrary commands.
- Debug: 144 unit, 50 transport/routing and 61 GUI checks passed (13 scheduler, 33 named-session, 15 isolated-read), no failures/skips in these runs. Actual native blocked-provider case returned at 826.34 ms for an 800 ms budget, independent PID completed and lease remained held until child exit.
- No resident scheduling service, priority/DAG, durable task journal, adaptive slots, Release rebuild or stable installation. See docs/validation/SCHEDULER_FOUNDATION.md.

### Development history — 0.14.0-dev.8.5

- Expand opt-in focused read process isolation to find, value and selector-based wait, alongside wait-text. Reject reference/cache access, menu queries, numeric sleep, ambiguous selectors and embedded NUL arguments in the restricted worker grammar. Carry only the command budget from the request environment.
- Isolated searches refuse uncertain window ownership, isolated value reads reject incomplete value/selected-text metadata, and isolated waits cannot establish absence from an unavailable target. Direct and incompatible daemon fallback remain prohibited for the four opted-in routes across C/Swift CLI and MCP.
- Final Debug: 141 unit, 25 transport/command, 25 isolation routing and 33 GUI checks passed, one external pointer check skipped, no failures. Four native blocked-read routes returned around 605–607 ms for a 600 ms budget; subsequent daemon version queries took 3.71–30.97 ms in that sample. The value case exercises its selector lookup, not a separately stalled value getter.
- Stateful observation snapshots/compact AX references, general IPC, concurrent dispatcher and writes are outside this isolation implementation. No Release rebuild or production installation. See docs/validation/ISOLATED_READ_ROUTES.md.

### Development history — 0.14.0-dev.8.4

- Add opt-in standalone focused wait-text isolation through the current daemon, configured by XYZLCU_READ_ISOLATION_MS (100...10000). Spawn only a restricted read grammar, inherit deadline and original binding, cap combined stdout/stderr at 1 MiB, discard expired or incomplete results.
- On timeout, signal only the exact unreaped disposable reader; do not signal target apps or write workers. Reject a new reader while the previous child remains unreaped. No global input or mutation fallback.
- C/Swift clients and MCP reject explicit isolation when the current daemon is unavailable, incompatible or direct mode is selected. Existing non-isolated behavior is retained by default.
- Final Debug: 140 unit, 25 transport, 7 isolation routing and 8 owned GUI checks passed. Actual 600 ms provider-blocked read returned in 606.59 ms; next daemon version query 53.11 ms while provider remained paused. Initial run 601.43/41.34 ms. No Release rebuild, general synchronous IPC isolation, write cancellation or formal distribution. See docs/validation/ISOLATED_WAIT_TEXT.md.

### Development history — 0.14.0-dev.8.3

- Bound unfocused deep searches and text presence traversal using complete counted child slices, deduplicated admission, 12,000 main nodes, 2,048 children per parent and existing bounded descendant-label limits. Refuse incomplete search and unknown ownership instead of returning an incomplete ordinal or false gone result.
- Bound window resolution, reject duplicate exact/geometry matches, and avoid geometry fallback for a known mismatching window ID. Bound legacy coordinate fallback, nearby search and scroll geometry array reads.
- Fingerprint observation samples at most 120 nodes and 1,024 characters per field; IPC failure invalidates the sample. Add cooperative deadline checks at search and counted child IPC boundaries.
- Final Debug: 138 unit tests, 25 transport/command checks, 76 owned GUI fixture checks, all passed. CLI/MCP safety policy passed. No release rebuild or production install. Synchronous provider IPC remains non-interruptible by this cooperative budget. See docs/validation/BOUNDED_DEEP_OBSERVATION.md.

### Development history — 0.14.0-dev.8.2

- Route remaining direct core AX actions and attribute writes through cooperative pre-dispatch deadline wrappers. Only operation-matching unsupported/not-implemented results permit optional fallback; ambiguous provider outcomes stop the route. Stop PID input from replaying via clipboard.
- Check deadline before new key/mouse pairs and drag steps; paired releases retain scope and policy checks but are not blocked solely by expiry. Browser accessibility setup retains the committed binding and reports failure/uncertainty.
- 138 Debug unit tests passed; 25 transport/command checks passed on each Debug and universal Release build; CLI/MCP policy checks passed on both. 20-client pressure fixture: 41 passed, 1 external pointer skip, 40 exact writes, 20/20 namespace cleanup. Focus rerun 20/20 after an initial border failure.
- Both universal binaries pass strict local ad-hoc signature verification. No production install or public release; synchronous AX IPC hard cutoff, native traditional menu acceptance and comprehensive release checks remain outstanding. See docs/validation/REMAINING_AX_DISPATCH.md.

### Development history — 0.14.0-dev.8.1

- Introduce per-command monotonic cooperative deadline scope, constrained by the inherited wire or private worker deadline. Default 120s; XYZLCU_COMMAND_TIMEOUT_MS accepts integer 100...120000.
- Add immediately-before-dispatch deadline checks to covered AX actions and scoped value writes, worker launch, selected searches and explicit sleep/wait. A previously dispatched operation cannot be cancelled by expiry. Preserve key down/up pairing.
- Expired stop requests no longer terminate the daemon. Restore daemon request environment, directory and inherited deadline after each request.
- Debug: 136 unit tests, 25 transport/command/batch checks, and eight owned GUI fixture suites (78 passed, 3 pointer checks skipped, 0 failed). CLI/MCP focus policy passed. Synchronous AX IPC hard cutoff, remaining legacy mutation routes and traditional app menu acceptance are outstanding. See docs/validation/COMMAND_DEADLINE.md.

### Development history — 0.14.0-dev.8

- Bound connected daemon request/reply exchanges with monotonic deadlines and 16 MiB request / 128 MiB reply caps. The server accepts only complete EOF-terminated requests and rejects expired wire deadlines before execution.
- Return exit 75 TRANSPORT_OUTCOME_UNCERTAIN after incomplete or invalid replies; never silently replay via local execution. Recognize only explicit version mismatch as the existing safe fallback. Strictly validate binary reply length.
- Stop CLI/MCP batches before the next step after their time budget expires, and stop on codes 5/75 even with continue-on-error. Existing in-flight AX actions are not cancelled by these changes.
- 134 Debug unit tests and 15 transport/batch checks passed. Whole-command deadline propagation, in-flight cancellation, complete regression and release remain outstanding. See docs/validation/TRANSPORT_DEADLINE.md.

### Development history — 0.14.0-dev.7

- Bound legacy AX find (including window lists, scoped click-el, value and wait selectors), exact child arrays, node admissions and numeric query parameters. Treat required attribute transport errors as incomplete searches; cap result lists without claiming uniqueness.
- Replace recursive full tree dump with bounded iterative traversal, explicit resourcePartial marker, depth and geometry validation.
- Bound traditional menu path and shortcut discovery, reject ambiguous explicit menu path labels and foreign-process menu elements, and stop shortcut fallback after uncertain menu press.
- 134 Debug unit tests passed. Final traditional AX fixture: 7 passed, 1 pointer check skipped, no failure. Earlier complete boundary run: 8 passed. Native traditional menu fixture did not expose the custom menu; actual menu action/shortcut and wide-menu acceptance remain outstanding. Regression failures/skips recorded separately. See docs/validation/BOUNDED_LEGACY_AX.md.

### Development history — 0.14.0-dev.6

- Bound focused scroll/scroll-to target discovery, full area discovery and coordinate hit fallback. Reuse complete child slices and ordinal search budgets; retain legacy unfocused search routes.
- Preflight requested scrollbar axes, reject nonfinite/invalid value plans, recheck window and live scrollbar before writing, and stop on uncertain provider outcomes or readback. A write already sent cannot be rolled back. Inspect before retrying.
- Check AXScrollToVisible capability before dispatch, avoid a write when the target is already visible, and retain the existing permitted AX focus fallback for non-named sessions.
- 132 unit tests and 29 isolated integration checks passed (8 scroll, 8 press, 6 popup-boundary, 7 native popup selection); CLI/MCP focus policy passed separately. The dev.5 native menu selection blocker was not reproduced in the fresh fixture. See docs/validation/BOUNDED_SCOPED_SCROLL_SEARCH.md.

### Development history — 0.14.0-dev.5

- Bound focused native popup candidate discovery, window menu discovery, explicitly associated menu children and exact item enumeration. Required metadata/child reads fail closed; a failure after opening may leave the popup open.
- 129 unit tests and 6 boundary integration checks passed; actual native option switch refused by existing input activity protection (4 passed, 1 skipped, 1 failed in that separate run). Not a release candidate ready for installation. See docs/validation/BOUNDED_SCOPED_POPUP_SEARCH.md.

### Development history — 0.14.0-dev.4

- Bound focused press search: 12,000 scheduled main nodes, 2,048 children per parent, 100 descendant caption nodes per candidate and 24,000 cumulative caption admissions. Refuse incomplete searches before dispatch; preserve ordered nth semantics without claiming uniqueness.
- 128 unit tests and 78 integration checks passed, zero failed/skipped, including a 2,100-button owned native view and existing async, WebKit and focus regressions. See docs/validation/BOUNDED_SCOPED_PRESS_SEARCH.md.

### Development history — 0.14.0-dev.3

- Bound async AXPress path discovery to 20,000 distinct scheduled nodes, 1,024 children per parent and 64 indices. Refuse incomplete discovery before a new worker receipt; worker reads one exact child per path step and rejects malformed, over-budget or cyclic paths.
- 125 unit tests, 32 agent-session and 4 over-width fixture checks passed; two external pointer comparisons skipped. Initial mutation search remains a separate next milestone. See docs/validation/BOUNDED_ASYNC_AX_PATH.md.

### Development history — 0.14.0-dev.2

- Bound observation-only child reads to 256 entries per node, content discovery to 2500 distinct scheduled nodes and compact projection to 5000. Deduplicate before scheduling; expose resourcePartial and suppress unchanged snapshot claims for resource-partial results.
- Actual native 300-button view and focus-read regression passed (one external desktop comparison skipped). Existing mutation searches are unchanged; see docs/validation/BOUNDED_AX_OBSERVATION.md.

### Development history — 0.14.0-dev.1

- Bound MCP stdio input lines to 1 MiB using chunked framing. Discard oversized requests completely, reject invalid UTF-8 and incomplete EOF messages, and continue with the next LF-delimited request. Screenshot outputs are unchanged.
- Add unit and real read-only MCP protocol acceptance, including 1,000 ordered pings. See docs/validation/BOUNDED_MCP_FRAMING.md.

## 0.13.0 — 2026-12-07

- Independent named background AX sessions, cooperative window ownership and per-application transaction gates.
- Scoped native file panels, popup menus, tables, custom web choices and slider value changes.
- Asynchronous AX receipts with provider return codes, explicit acknowledgment of uncertain outcomes, worker identity and gate diagnostics.
- Optional explicit scoped async AX messaging timeout (250–10000 ms) and observed provider-call duration. This is not cancellation or a whole-command deadline.
- Bound retained screenshot baseline pixel storage to four entries and 96 MiB per process. Preserve original resolution and commit baselines only after successful output.
- Synchronize live-frame publication, failure and stop state. Release retained frames on terminal state, reject late callbacks and fix an allocation failure path in pixel scaling.

The detailed development history below records the features incorporated in this release.

### Development history — 0.13.0-dev.8

- Add range-control CLI and range_control MCP for scoped native AXSlider inspection and semantic value setting by exact AXIdentifier, with paired expected old and desired new values.
- Require finite numeric range/value, enabled and writable state, reciprocal window ancestry, unchanged identity/state before dispatch and existing transaction checks. No-op equal values; verify exact value and range after dispatch.
- Native AppKit acceptance checks actual NSSlider values/callbacks, disabled controls, malformed/out-of-range/stale inputs, another window and named MCP. No arbitrary drag, simulated mouse, activation or forced input fallback.

## Previous development candidate — 0.13.0-dev.7

- Add web-choice CLI and web_choice MCP for an exact enabled button in an already-open labelled group in one document AXWebArea, including named sessions.
- Bound discovery to the original window, require reciprocal ancestry for the actual group/item/state marker, exact unique labels and unchanged identities before dispatch; do not mistake unrelated flattened WebKit wrapper nodes for actionable ancestry.
- Verify the same independent state button's exact title change and disappearance of the group after one AXPress. This is AX state verification, not business verification or permission to replay.
- Actual local WKWebView acceptance covers duplicate outside-group buttons, missing/disabled items, stale state refusal, cross-window refusal, named MCP and independent fixture DOM counts. No production browser scripting or global input.

## Previous development candidate — 0.13.0-dev.6

- Add scoped native AXTable inspection, bounded AXRows paging, provider-visible row selection by zero-based index and exact first-cell text, and a verified vertical-scrollbar fraction setter.
- Expose table-rows CLI and table_rows MCP, including named agents. Mutations acquire existing session/application transaction gates; no HID, PID input, activation, or clipboard fallback.
- Refuse missing/ambiguous table identifiers, unproven ancestry, mismatched row text, offscreen selection and mixed/malformed action arguments. Verify provider selection and scrollbar readback.
- Native 512-row NSTableView acceptance includes offscreen paging, distant selection after scroll, same-count reorder refusal, cross-window refusal and named MCP read/write acceptance. Not a universal web virtualization or stable-record-key solution.

## Previous development candidate — 0.13.0-dev.5

- Record worker process birth alongside PID and expose point-in-time worker identity, receipt age, session/application lock observations, and receipt-change diagnostics in worker-status / MCP worker_status.
- Gate probes use existing private regular files and brief nonblocking shared flocks. They never create or unlink lock files or force an active lock to release; they are diagnostic only.
- Real disposable-worker termination integration test demonstrates that the recipient can complete an already received AX action after the worker exits. Both kernel gates release, the original receipt remains uncertain, a repeat is blocked until explicit acknowledgment, and a distinct subsequent action can complete.
- No production kill, cancellation, hard deadline or automatic replay facility is introduced. Process identity matches do not prove responsiveness; receipt age is wall-clock advisory only.

## Previous development candidate — 0.13.0-dev.4

- Scoped asynchronous AXPress returns a task UUID and persists one private, bounded latest receipt per session namespace. Read through worker-status or MCP worker_status. Record provider return, not business verification.
- Record prepared/invoking/AX-returned/provider-error/pre-invocation-refusal/launch-failure phases. Do not infer completion or worker liveness from elapsed time.
- Block new asynchronous dispatch after a nonterminal receipt or provider error until explicit uncertainty acknowledgment; worker-ack requires the exact latest UUID and both transaction gates. Acknowledgment is not cancellation, completion, verification, or permission to replay the action.
- Real AppKit slow-action test observed a finished action despite AX error -25204. Fast action independently verified AX success and one counter increment. Simulated interrupted record and active-worker acknowledgment refusal tested.

## Previous development candidate — 0.13.0-dev.3

- Publish complete, owner-only 0600 focus and reservation records through an exclusive same-directory temporary inode and atomic rename. No post-publication chmod window. This is process-crash atomicity, not power-loss durability.
- Validate the session flock inode, distinguish SESSION_TRANSACTION_BUSY and APP_TRANSACTION_BUSY from other lock failures, and tolerate a session directory disappearing during a bounded ownership scan.
- Once an exact focus identity is proven, an explicit pid: selector is checked against that PID rather than re-resolved through LaunchServices. Other PIDs and unproven targets remain refused.
- Add an owned 20-client contention suite, covering 60 claims, four windows across two native processes, 40 verified direct AX writes, bounded pre-dispatch busy retries, and independent readback. No automatic mutation retry in the production client.

## Previous development candidate — 0.13.0-dev.2

- Reserve exact focused document windows across current-version sessions, including independent named agents and custom-root default focus clients. A second owner receives WINDOW_ALREADY_RESERVED before any AX mutation.
- Check pre-existing canonical/default and named focus records during migration. Failed claims and switches do not replace the original session. Revalidate the captured binding after acquiring both mutation gates.
- Persist private atomic reservation records keyed by PID/window ID/process birth/session. Stale unmatched records can be reclaimed; malformed or unprovable ownership fails closed. Open private records without following the final symlink.
- Release only the old session's reservation after its authoritative binding is released or replaced. Cleanup is nonblocking with a recoverable deferred result when the app gate is busy.
- Real AppKit acceptance covers concurrent claims, failed switches, custom-root/default conflict, normal release, simulated stale record recovery and malformed record refusal. Live Safari migration verified with the existing default binding unchanged. This is cooperative ownership, not OS-level isolation.

## Previous development candidate — 0.13.0-dev.1

- Add named, independent background AX-only agent sessions with explicit document IDs, private per-agent bindings, separate MCP processes and named MCP configuration exports.
- Keep the legacy default session compatible; serialize focused writes across current-version clients per application PID. Distinct application processes may execute concurrently; same-app windows remain conservatively serialized.
- Preserve both session and application transaction flocks across native asynchronous AX workers through inherited descriptors.
- Named text writes use the exact writable AXValue with verified readback, without changing keyboard focus or falling back to PID/global keyboard input or shared clipboard. Unbound, active foreground and uncertain targets fail closed.
- Add real two-process, three-window integration tests for independent bindings, concurrent writes, same-process contention, MCP routing and asynchronous lock lifetime. Preserve existing native file panel and focus integration checks.
- Named sessions are cooperative namespaces, not OS-level security boundaries. Provider-specific disabled controls, arbitrary drag/keyboard workflows and external clients remain outside the supported concurrency guarantee.

## Previous development candidate — 0.12.3-dev.3

- Separate provider-confirmed selection from confirmation readiness; report row, outline and button diagnostics.
- Add scoped cancellation and an explicit alternate AXSelected row setter for one proven regular file. No automatic retries or alternate file acceptance, no override of disabled confirmation.
- Add owned NSOpenPanel integration tests with independent URL and selection/completion callbacks, an isolated focus session, and wrong-file refusal checks.
- Live Safari reproduced disabled confirmation in both monthly and annual subscription screenshot panels, even with both native selection routes. Do not claim this provider-specific issue is resolved.
- Verified actual passive pointer activity outside the bound background window while the screen-sharing application remained frontmost.

## Previous development candidate — 0.12.3-dev.2

- Add a scoped attached-file-panel route for AppKit open-panel sheets with separate CG window IDs. Verify the exact parent document, same process and reciprocal AX relationships; support inspection, sidebar navigation, row selection, explicit absolute path selection, directory disclosure and separately confirmed file acceptance.
- Serialize synchronous focused writes and focus changes using the existing shared cross-process lock. Preserve the private asynchronous popup worker's existing session and element checks. This is not independent multi-window sessions.
- In proven native popup/file-panel AX transactions, tolerate only passive activity outside the verified background target while discrete input counters and target state remain stable. Keep global activity diagnostics, explicit strict mode and conservative refusal when attribution is uncertain.
- Distinguish native panel acceptance from the website's upload success. No blind retry, no general window-scope relaxation, no new permissions.
- Real Safari: directory selection, exact file-path readback, disclosure and approved review-image acceptance verified; App Store Connect displayed the saved image. Nested file rows remain provider-dependent.

## Previous development candidate — 0.12.3-dev

- Fix scoped native popup selection in Safari and similar accessibility providers when an open menu appears as a transient child of the selected window rather than a child of the popup.
- Require the exact popup and item titles, unique enabled item, current focus session, explicit popup association or a single newly appeared anchored menu inside the exact selected window. Recheck the association immediately before AXPress, and verify the popup value after dispatch. Ambiguous, stale or foreign menus remain refused. No mouse, keyboard, application-menu or foreground fallback.
- Add deterministic menu ownership and exact-selection regressions. Ordinary window guards, strict identity APIs and release installation rules remain unchanged.

## 0.12.2 — 2026-12-02

- Filter the ordinary window list by PID, exact app name or bundle ID in both the CLI and MCP. The previous CLI accepted a PID and returned other apps' windows.
- Keep the selected window usable if its optional focus border fails to start. Start, switch and status report the border state independently of the window binding.
- In background sessions, missing-permission diagnostics identify the responsible host and its System Settings pane, with a passive check to run in the original client.
- Wait for the background test app to exit before removing its directory. The test app also exits when its test runner is forcibly stopped.

## 0.12.1 — 2026-12-01

- Invalidate compact Accessibility references when another client switches or stops the focus session. Recheck the binding before returning a focused read, including reads that finish after a window switch.
- Allow the ordinary CLI and MCP window lock to select a capture target when Accessibility is unavailable. ScreenCaptureKit uses the host's Screen Recording grant. Accessibility reads and edits check their own grant when used.
- Commit a screenshot diff baseline after the command succeeds. Retrying a failed export returns changes since the last successful frame. Full-size images and capped previews share the four-entry cache with separate baselines.
- `wait-text` searches live text attributes without collecting frames and control state for every candidate. It retains the previous descendant-label search when a provider rejects batched reads or traversal reaches its node budget.

## 0.12.0 — 2026-12-01

- Switch a running focus session directly to a visible window with `focus switch --window-id N` or the MCP `focus` tool. Failed selection keeps the previous binding. Repeating a successful selection preserves the session and border.
- Use `check --permission accessibility` (also supported for screen recording and input monitoring) to inspect one permission and its responsible host. Ordinary daemon startup skips permission queries used only for logging.
- Resolve a focused screenshot against the current on-screen window list first on macOS 14 and later. Compare the selected window and its owner again before returning the captured image.
- A ScreenCaptureKit timeout ends the affected capture. A later request in the same MCP or daemon process can capture again, including when the previous callback arrives late.
- After inserting through Accessibility, verify the UTF-16 caret as well as the resulting text. In Electron text areas that reset the caret on a whole-field write, restore it to the end of the insertion before reporting success.

## 0.11.0 — 2026-12-01

- Batch accessibility reads and stop after the requested match in single-result actions and waits. Full lists keep their traversal order. Ordinary action verification still reads the live target.
- Support conditional `observe` responses in CLI and MCP. Clients can compare a fresh observation with a window-scoped token and omit repeated summary text.
- Skip unchanged image bands when comparing screenshot pixels. Limit border occlusion queries to the target and windows above it, and poll less often while the target is offscreen.

## 0.10.0 — 2026-12-01

- Make bare `request` a status query. Only an explicit, missing permission invokes its system request. Report the host and the appropriate command on permission failures. Add a read-only MCP `focus_status` tool.
- Support labels inside pressable controls in the selected window. Stop on ambiguous Accessibility replies to prevent duplicate clicks. On focus start, ask selected Chrome or Electron processes to expose web controls when the host already has Accessibility permission.
- Validate and publish the client and core together, preserve signing identity on signed upgrades, and restore the previous complete installation with `./build.sh --rollback`.

## 0.9.0 — 2026-12-01

- Select the current app window with `focus start` through the CLI or MCP. Pin subsequent operations to that window until `focus stop`. The optional animated border follows the window and respects Reduce Motion.
- Use window-scoped Accessibility clicks and scrolling during focus. Global overrides, pointer movement and foreground activation are refused while focus is active.
- Restore standalone CLI and MCP controls from 0.7.1, make screen prewarming opt-in, export stdio client settings with `mcp-config`, and optionally sign builds with an existing identity.

## 0.8.1 — 2026-11-15

- Add an explicit owner-selected `screenshot --assurance practical --request-fd N --output-dir DIR --json` route on macOS 14.2+. Strict remains the default with unchanged v0.8.0 refusals; AX, input/actions, open-app, daemon/batch/MCP capture and consumer admission remain unavailable.
- Compare the complete caller lock binding before and after fresh exact-window SCK capture, including PID/start time, signing/cdhash/executable hash, bundle ID, window ID/owner/layer/frame/on-screen state. Retain protected-app denial and fail closed without publishing pixels on mismatch.
- Publish schema-versioned practical proof with nonce, pre/post observations, timing, encoded-byte SHA-256, normalized raw-pixel SHA-256 and a private output path. Require an existing real 0700 directory with no extended ACL, no-follow path traversal, and an exclusive 0600 ACL-free output file.
- Document the residual millisecond-scale same-process window-reuse risk, embedded sensitive-content/family attribution gaps, lack of authenticated/replay-protected consumer authority and caller-owned lock/consent/nonce lifecycle in [the practical contract](docs/IDENTITY_PROOF_PRACTICAL.md).
- Add deterministic mismatch/policy/hash/strict-separation tests and extend the owned background fixture for practical capture with explicit TCC SKIP behavior. The release checks exercised the practical capture path alongside historical CLI behavior.

## 0.8.0 — 2026-11-15

For the original compatibility limits and verification results, see the [archived 0.8.0 release notes](docs/RELEASE_NOTES_0.8.0.md).

- Add strict identity protocol/schema, duplicate-key rejecting bounded JSON parser, canonical hashing, injectable guarded coordinator, single-use request nonce ledger, and atomic host pending-response consumption. Real Swift tests cover process/signature/window/AX replacement, policy, publication, nonce and schema failures with zero-dispatch assertions.
- Add native execution-time process observation and complete expected-process revalidation, including kernel seconds/microseconds, boot, executable file/digest, runtime/static signing and nonce echo. Diagnostic process observations remain separate from content Success proofs.
- Add fixed-path user-only protected policy loading with descriptor-relative no-follow opens, owner/mode/link/size checks and explicit overlay continuity. Built-in protected seeds remain denied when publisher pins are unverified.
- Add bounded owner window catalog with redacted protected entries and explicit thumbnail unavailability. Implement one-shot exact-window SCK and no-argument background NSWorkspace dispatch services behind unavailable reviewed-provider gates.
- Intentionally refuse legacy input, AX content, capture, activation, unsafe/PID/global routes and aliases across CLI, daemon, batches and MCP. Disable legacy display prewarm; no global flag bypass exists. Proof descriptors are never relayed to protocol 2 or an overridden core.
- Generic window/element/surface continuity, authenticated consumer bootstrap/transport, launch trust/exact launch and positive thumbnail/content/launch acceptance remain deferred. The protected-app policy remained active for the structured interfaces.
- Add only-owned-background-fixture integration with named TCC/provider SKIPs, replace the old TextEdit recipe, verify local ad-hoc signatures, and release built binaries without Actions/CI.

## 0.7.1 — 2026-11-14

- Add an unlocked global input safety gate across CLI, daemon and MCP: HID/session keyboard events, HID mouse click/move/drag/scroll, and activation (including implicit/open-to-front) require explicit `--allow-global` or an intended `--app` / `--pid` already frontmost. Recheck immediately before each event batch and stop if the frontmost target changes. Refuse before creating a global CGEvent with non-zero status, `ok:false`, `GLOBAL_INPUT_REFUSED`, and the actual frontmost app. AX-only and `postToPid` routes are unchanged; auto routing cannot bypass the gate.
- Never accept `XYZLCU_ALLOW_GLOBAL=1` as authorization. MCP tools that can emit global input expose `allowGlobal` (boolean, default `false`) and use the same gate.
- A failed `lock`, including bad/empty window IDs, unknown options or missing targets, writes a persistent `lock-failed` tombstone and updates daemon state. Subsequent input fails with `LOCK_FAILED` until explicit `unlock` or a successful `lock`. Empty/missing option values are hard argument errors and never consume the next option.
- Keep health/check/probe diagnostics passive: they never emit global keyboard/mouse input.
- Extend permission-free selftests with CLI/C-client/MCP refusal paths, failed-lock chaining, option validation and rejected environment bypass. Tests never emit global input or activate apps. Keep background AX/pid routes intact; GUI acceptance remains a separate check.

## 0.7.0 — 2026-11-14

- Make **Single-window background control** the headline feature. `lock` / MCP `lock` default to strict process+window scope: AX/pid only, no activation/raise, pointer warp, global HID, clipboard fallback, broad app menus or silent foreground fallback. Reject conflicting target selectors and unsafe `--no-lock` bypasses; corrupt/unreadable lock state fails closed, and an exited target retains its lock until explicit recovery. Errors include `error: "refused: would use global input"` and an actionable `hint`.
- Add command-local `--allow-foreground` / `--allow-global` (MCP `allow_foreground` / `allow_global`) and persistent `lock --unsafe` / MCP `unsafe`. Global HID still checks the intended frontmost target. Strict menus allow only scoped edit commands; app-wide/unknown menus, `check --probe`, permission requests, open/activate/hide/movewin/replay/move/drag are refused unless explicitly relaxed. Both READMEs contain the side-effect audit.
- Use ScreenCaptureKit `SCContentFilter(desktopIndependentWindow:)` exclusively for every targeted/locked window screenshot, including pid/window-id targeting. Covered and partly off-screen windows use the OS backing surface. Window screenshots/diffs report window-relative coordinates and a separate global window frame. No desktop crop, full-display or CLI capture fallback. Window capture supports macOS 13 through a one-frame SCStream and macOS 14+ through SCScreenshotManager/live streams; `--cli` with a window target is refused. Minimized/other-Space capture remains OS-dependent.
- Harden public `CGEvent.postToPid` mouse/Unicode/key/scroll routes: confirm the target AX key window, convert window points to event global locations, tag window-number fields, hold down/up events, and avoid shared HID event state. No private SLEvent posting symbols. Report `route`, `verified` and a reason when delivery/effect cannot be verified; bounded AX state change does not prove the semantic outcome of a command.
- Add `set-text` (alias `settext`): AX-focus within the target app, AXValue write/readback, then AXSelectedText or pid Unicode where supported; background `type` uses the same focus-first routes. Stop on an ambiguous accepted AX write instead of risking duplicate fallback. Pid replacement requires readable text and verified full selection. Explicit paste is globally guarded before touching the clipboard.
- Add `frontmostBefore`, `frontmostAfter` and `contention` snapshots to JSON objects. `--assert-no-contention` / MCP `assert_no_contention` fails on observed pointer/frontmost changes. Snapshots do not prove continuous isolation or prevent an app from activating itself; async worker completion and later app effects/contending input are outside the parent response's observation interval; list/plain/binary formats keep their existing shape.
- Add isolated manual `scripts/bg_selftest.sh`: `open -g` a temporary TextEdit document, strict lock, AX text, pid Unicode, AX range selection/readback, window capture and value/frontmost/pointer assertions with a PASS/FAIL/SKIP table. Disabled inactive-app menus are an expected SKIP. Poll a unique document title, handle a blocking Open panel, and close only the disposable AX window without quitting TextEdit. It never sends global input, does not overwrite an existing lock and retains artifacts. Run only with real GUI/TCC permissions.
- Fix pid-only screenshot selector conflicts; rank app owners and windows by usable on-screen layer-0 windows, title and area, excluding transparent/tiny/off-screen helpers. Retain explicit window-ID targeting and report chosen ID/title/frame. Add synthetic ranking and conflict regressions.
- Add `--pid` targeting; deep `press --nth/--list/--async`, native popup `select`, `scroll-to` / `scroll --ax`, `wait-text` and text-only `observe`; preserve old command forms and JSON fields where safety permits.
- Add click/key holds (60 ms click, 75 ms hover, 30 ms key by default), structured responsible-process TCC diagnostics, `request --open`, focused compact AX output, half-scale JPEG MCP screenshots and `max_side`.
- Add permission-free CLI/C-client/MCP selftests for parsing, targeting and safety policy. GUI behavior remains a separate acceptance gate.

Build and pure-logic tests are separate from real-app acceptance. GUI behavior and timing need verification on a Mac with the appropriate AX/TCC permissions; historical benchmark tables are not v0.7.0 measurements.

## Earlier versions

| Version | Summary |
|---|---|
| 0.6.1 | Window-locked background mode, MCP lock, screenshot `-o`, remote-panel routing and content-first compact AX. |
| 0.6.0 | Cached app table, batched AX reads, compact numbered refs, display-stream window crops and stale-daemon restart. |
| 0.5.0 | Tiny C forwarding client, parallel PNG/JPEG/HEIC, prewarmed capture streams, binary daemon protocol, MCP batch and image diffs. |
| 0.4.2 | In-memory screenshots, persistent capture streams and stdio MCP server. |
| 0.4.1 | In-process screenshot callback fix and LCU benchmark scripts. |
| 0.4.0 | AX/pid/menu/paste input routes, active event-stream diagnosis, window guards and listen-only record/replay. |
| 0.3.1 | AX insert/settext/value, menu command, typing route selection and blocked-keyboard detection. |
| 0.3.0 | Resident daemon, window/region/fast capture, find/click-el/wait, batch error handling and app-targeted keys. |
| 0.2.0 | Faster input/capture, run/batch and tap diagnostics. |
| 0.1.0 | Initial dependency-free macOS GUI control CLI. |

### Follow-up validation (dev.5, no binary change)

- Configurable bounded stress suite with up to 50 clients/concurrent slots, write rounds, duration, CLI latency sampling, recipient RSS observations, exact-binding retry checks, and owned-namespace cleanup verification.
- Actual MBP run: 200 claims, 400 independently verified writes, 423 typed busy denials, 39 integration checks passed. See docs/validation/AGENT_SCALE_SOAK.md.
