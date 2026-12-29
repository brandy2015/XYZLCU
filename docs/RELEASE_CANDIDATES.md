# XYZLCU 统一候选版本清单 / Release candidate baseline

2026-12-27 · [v2.0.0-rc.2 整合预发布版 / Unified pre-release](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.2) · [下载说明 / Downloads](release-notes/v2.0.0-rc.2.md)

2026-12-27 · [v2.0.0-rc.1 历史候选版 / Previous candidate](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.1)

RC2 基于 `8ce06ad`，源码以标签 `v2.0.0-rc.2` 为准。通用 ZIP 内只有一个 XYZLCU.app，任务核心随主程序提供。正式版安装指南仍对应 `v1.1.7`。

RC2 builds on `8ce06ad`. The tag `v2.0.0-rc.2` identifies its source. The universal package records the full commit in `BUILD_MANIFEST.json`. Stable installation instructions still use `v1.1.7`.

## Core CLI / MCP

| Version | State | Source / evidence |
| --- | --- | --- |
| 2.0.0-dev.2026122901 | main · build 50 · 未发布 / Unreleased | [合并验证 / Merge checks](validation/MAIN_MERGE_20261229.md) |
| 2.0.0-rc.5 | 本地候选，未发布 / Local only, unpublished · build 49 | `5069c01` + working tree · [Safari AX and capture](validation/SAFARI_WEB_RC5_20261229.md) |
| 2.0.0-rc.4 | **本地候选，未发布 / Local only, unpublished** · build 48 | `5069c01` + working tree · [窗口接管、并发操作与验证边界 / Handoff and limits](validation/SKYDIVE_HANDOFF_RC4_20261229.md) |
| 2.0.0-dev.20261229 | Unpublished peer review branch · 开发构建 48 | [Build verification and limitations](validation/PEER_UPDATES_20261229.md#build) · `feat/peer-updates-20261229` |
| 2.0.0-rc.3 | [预发布 / Pre-release](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.3) · app source `888d95e` | [登录时自动启动 / Launch at Login](validation/LOGIN_ITEM_20261228.md) |
| 2.0.0-rc.2 | [预发布 / Pre-release](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.2) | [XYZLCU 主应用与 Codex 任务 / Unified app](validation/XYZLCU_UNIFIED_20261227.md) · [说明 / Notes](release-notes/v2.0.0-rc.2.md) |
| 2.0.0-rc.1 | [预发布 / Pre-release](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.1) | [一句话启动、后台进度和停止 / Codex tasks in Quick](validation/XYZLCU_2_0_0_RC1_20261227.md) |
| 1.2.0-dev.38 | **原开发检查点 / Previous local preview** on `61df530` | [核对目标编号和收尾口令 / Review window and cue checks](validation/CODEX_REVIEW_AND_CUE_20261227.md) |
| 1.2.0-dev.37 | **原开发检查点 / Previous local preview** on `61df530` | [确认后进小窗 / Floating progress after review](validation/CODEX_APPROVAL_PROGRESS_20261227.md) |
| 1.2.0-dev.36 | **原开发检查点 / Previous local preview** on `61df530` | [小窗分步进度和暂停补充 / Step markers and paused notes](validation/CODEX_PROGRESS_STEPS_20261227.md) |
| 1.2.0-dev.35 | **原开发检查点 / Previous local preview** on `61df530` | [已有原稿与汇总稿的全文口令 / Full-text cue and floating progress](validation/CODEX_FULL_PHRASE_20261227.md) |
| 1.2.0-dev.34 | **原开发检查点 / Previous local preview** on `61df530` | [多稿本机预览和汇总 / Combine selected drafts locally](validation/CODEX_DRAFT_COLLECTION_20261227.md) |
| 1.2.0-dev.33 | **原开发检查点 / Previous local preview** on `61df530` | [空白面板说一句 / One phrase from the panel](validation/CODEX_PANEL_PHRASE_20261227.md) |
| 1.2.0-dev.32 | **原开发检查点 / Previous local preview** on `61df530` | [菜单找回进度与操作归属 / Restore hidden progress](validation/CODEX_RESTORE_PROGRESS_20261227.md) |
| 1.2.0-dev.31 | **原开发检查点 / Previous local preview** on `61df530` | [对照选段并合并 / Review and merge a revised passage](validation/CODEX_EXCERPT_MERGE_20261227.md) |
| 1.2.0-dev.30 | **原开发检查点 / Previous local preview** on `61df530` | [选段说一句 / One request for a selected passage](validation/CODEX_EXCERPT_VOICE_20261227.md) |
| 1.2.0-dev.29 | **原开发检查点 / Previous local preview** on `61df530` | [按步骤核对面板操作 / Task and step controls](validation/CODEX_PANEL_ACTIONS_20261227.md) |
| 1.2.0-dev.28 | **原开发检查点 / Previous local preview** on `61df530` | [按任务停止与暂停计时 / Task-specific menu Stop and elapsed time](validation/CODEX_STOP_AND_TIME_20261227.md) |
| 1.2.0-dev.27 | **原开发检查点 / Previous local preview** on `61df530` | [选段新建独立文稿 / Start a draft with a selected passage](validation/CODEX_DRAFT_EXCERPT_20261227.md) |
| 1.2.0-dev.26 | **原开发检查点 / Previous local preview** on `61df530` | [本稿写作要求与提交前核对 / Per-document writing preferences and preview validation](validation/CODEX_WRITING_STYLE_20261227.md) |
| 1.2.0-dev.25 | **原开发检查点 / Previous local preview** on `61df530` | [补充后自动回到小窗 / Return to progress after a note](validation/CODEX_GUIDANCE_RETURN_20261227.md) |
| 1.2.0-dev.24 | **原开发检查点 / Previous local preview** on `61df530` | [分步暂停后补一句 / Resume with a note](validation/CODEX_SPOKEN_GUIDANCE_20261227.md) |
| 1.2.0-dev.23 | **原开发检查点 / Previous local preview** on `61df530` | [按钮步骤预览与停止 / Button preview and Stop](validation/CODEX_BUTTON_PREVIEW_20261227.md) |
| 1.2.0-dev.22 | **原开发检查点 / Previous local preview** on `61df530` | [文稿快捷键和保存核对 / Draft keys and version checks](validation/CODEX_DRAFT_KEYS_20261227.md) |
| 1.2.0-dev.21 | **原开发检查点 / Previous local preview** on `61df530` | [本机图片转可编辑文字 / Review local PNG text](validation/CODEX_IMAGE_TEXT_20261227.md) |
| 1.2.0-dev.20 | **原开发检查点 / Previous local preview** on `61df530` | [单次口令与进度小窗 / One phrase with floating progress](validation/CODEX_ONE_PHRASE_20261227.md) |
| 1.2.0-dev.19 | **原开发检查点 / Previous local preview** on `61df530` | [空回车先预览示例 / Editable examples before submission](validation/CODEX_EXAMPLE_PREVIEW_20261227.md) |
| 1.2.0-dev.18 | **原开发检查点 / Previous local preview** on `61df530` | [进度小窗暂停并补充 / Pause writing from floating progress](validation/CODEX_COMPACT_PAUSE_20261227.md) |
| 1.2.0-dev.17 | **原开发检查点 / Previous local preview** on `61df530` | [口令提交后自动显示进度小窗 / Automatic floating progress](validation/CODEX_AUTO_COMPACT_20261227.md) |
| 1.2.0-dev.16 | **原开发检查点 / Previous local preview** on `61df530` | [一句话分步写作 / Plan and write from one phrase](validation/CODEX_SPOKEN_STEPS_20261227.md) |
| 1.2.0-dev.15 | **原开发检查点 / Previous local preview** on `61df530` | [本机找窗口 / Local window search](validation/CODEX_WINDOW_SEARCH_20261227.md) |
| 1.2.0-dev.14 | **原开发检查点 / Previous local preview** on `61df530` | [文稿切换 / Switching drafts](validation/CODEX_DRAFT_SWITCHING_20261227.md) |
| 1.2.0-dev.13 | **原开发检查点 / Previous local preview** on `61df530` | [悬浮任务进度 / Floating progress](validation/CODEX_TASK_COMPACT_20261227.md) |
| 1.2.0-dev.12 | **原开发检查点 / Previous local preview** on `61df530` | [一句话唤起 / Start on opening](validation/CODEX_TASK_SUMMON_20261227.md) |
| 1.2.0-dev.11 | **原开发检查点 / Previous local preview** on `61df530` | [编辑和复制 / Editing and copying](validation/CODEX_TASK_EDITING_20261227.md) |
| 1.2.0-dev.10 | **原开发检查点 / Previous local preview** on `61df530` | [暂停并补充要求 / Pause and adjust](validation/CODEX_WRITING_PAUSE_20261227.md) |
| 1.2.0-dev.9 | **原开发检查点 / Previous local preview** on `61df530` | [分步完成文稿 / Write in steps](validation/CODEX_WRITING_STEPS_20261227.md) |
| 1.2.0-dev.8 | **原开发检查点 / Previous local preview** on `61df530` | [粘贴和拖入原文 / Paste or drop text](validation/CODEX_TEXT_ENTRY_20261227.md) |
| 1.2.0-dev.7 | **原开发检查点 / Previous local preview** on `61df530` | [按钮跟进 / Follow-up clicks](validation/CODEX_FOLLOW_UP_20261227.md) |
| 1.2.0-dev.6 | **原开发检查点 / Previous local preview** on `61df530` | [跨睡眠的确认期限 / Review expiry](validation/CODEX_WORKSPACE_20261227.md) |
| 1.2.0-dev.5 | **原开发检查点 / Previous local preview** on `61df530` | [原文与导出 / Source preview and export](validation/CODEX_SOURCE_20261227.md) |
| 1.2.0-dev.4 | **原开发检查点 / Previous local preview** on `61df530` | [文稿续改与退出 / Revisions and quit](validation/CODEX_REVISIONS_20261227.md) |
| 1.2.0-dev.3 | **原开发检查点 / Previous local preview** on `61df530` | [后台进度与停止 / Background activity and stopping](validation/CODEX_ACTIVITY_20261227.md) |
| 1.2.0-dev.2 | **原开发检查点 / Previous local preview** on `61df530` | [Codex 任务 / Codex tasks](validation/CODEX_TASKS_20261227.md), [设计依据](CODEX_REUSE.zh-CN.md) |
| 1.2.0-dev.1 | **原开发检查点 / Previous local preview** on `61df530` | [Quick Actions](validation/QUICK_ACTIONS_20261226.md), [OCR](../codex.md#ocr-20261226) |
| 1.1.7 | 安装指南对应版本 / Release used by the installation guides | [Tag v1.1.7](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.7) at `790a7ce`, [English](../README.md#quick-start), [简体中文](../README.zh-CN.md#快速开始) |
| 1.1.0 | 历史稳定版 / Historical stable release (`hyper` speed tier, live frame stream, checked clicks, `xyzlcu live`, 44 MCP tools) | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.0) |
| 1.0.1 | Readiness UI, 12-language i18n, MCP doctor fix | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v1.0.1) |
| 1.0.0 | First stable release (promoted 0.15.1–0.15.3 line) | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v1.0.0) |
| 0.14.1 | Historical stable release | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.1), [acceptance](validation/RELEASE_0.14.1.md) |
| 0.14.2-rc.1 | Historical untagged candidate; ancestor of main | [afaeecb](https://github.com/brandy2015/XYZLCU/commit/afaeecb1577e48b9847dd4dbfe51522bb2e642c1), [acceptance](validation/RELEASE_0.14.2_RC1.md) |
| 0.14.2-rc.2 | Published pre-release; ancestor of main | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.2), [acceptance](validation/RELEASE_0.14.2_RC2.md) |
| 0.14.2-rc.3 | Published pre-release; ancestor of main | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.3), [acceptance](validation/RELEASE_0.14.2_RC3.md) |
| 0.14.2-rc.4 | Published pre-release; ancestor of main | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.4), [acceptance](validation/RELEASE_0.14.2_RC4.md), [mixed checks](validation/RELEASE_0.14.2_RC4_MIXED.md) |
| 0.14.2-rc.5 | Historical published pre-release; ancestor of main | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.5), source ef7205c5b4e4c285f088802f4fc0c6d583182ab1, [integration](validation/MAIN_INTEGRATION_20261208.md), [AX regression](validation/BACKGROUND_WEB_TEXT_RC5_20261209.md) |
| 0.14.2-rc.6 | Historical published pre-release; ancestor of main | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.6), source d60faa48b84a6c496349414b9abfebe1b1d3b8b8, [source acceptance](validation/RELEASE_0.14.2_RC6.md), [distribution verification](validation/RELEASE_0.14.2_RC6_DISTRIBUTION.md) |
| 0.14.2-rc.7 | Previous published pre-release; ancestor of main | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.7), [scheduler acceptance](validation/RELEASE_0.14.2_RC7.md); published 2026-12-09T09:04:01Z; source 82a6e76, downloaded archive verified |
| 0.14.2-rc.8 | Historical integrated UI source candidate, not published | [UI acceptance](validation/UI_REFRESH_20261209.md), [candidate notes](RELEASE_NOTES_0.14.2_RC8.md); 181 XCTest, 20 actual native focus checks and universal Release |
| 0.14.2-rc.9 | Current published opt-in pre-release | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.9), [integrated and distribution acceptance](validation/UNIFIED_RC9_20261209.md); exact tag b880300; stable gates remain open |
| 0.14.3 | Previous published opt-in pre-release | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.3), [acceptance](validation/RELEASE_0.14.3.md) |
| 0.15.0 | Published opt-in development preview, development branch | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.15.0), [actual distribution verification](validation/RELEASE_0.15.0_20261215.md); stable gates remain open |
| 0.15.1-dev.1 | Unpublished development continuation on `dev/0.15.0-agent-identity` | [Control-center notes](validation/AGENT_CONTROL_CENTER_0.15.1_DEV1.md); not a release, tag, or production Agent |
| 0.15.3-dev.1 | Unpublished breakthrough continuation on `cursor/breakthrough-upgrade-0.15.3-938f` | [Breakthrough notes](BREAKTHROUGH_UPGRADE_0.15.3.md); not a release, tag, or production install |

### 2.0.0-rc.1 试用范围 / Candidate scope

[候选说明 / Release notes](RELEASE_NOTES_2.0.0_RC1.md) · [验证 / Evidence](validation/XYZLCU_2_0_0_RC1_20261227.md)

独立 Quick 应用可从[预发布页](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.1)下载。输入一句要求即可规划写作或练习任务。可看进度、暂停分步写作或停止后续工作。展开再收起后，小窗在同一任务中保留位置。操作外部按钮仍需辅助功能权限、明确选窗和逐份确认。应用版本 2.0.0，构建号 45，候选标记 2.0.0-rc.1。候选包使用 ad-hoc 临时签名，未公证。

The local Quick app uses the signed-in Codex CLI for drafts, Practice and reviewed button plans. Floating progress remembers its location during a task. Stop prevents subsequent work and preserves completed draft items. External actions require a separate review and Accessibility for the running host. The local bundle uses 2.0.0, build 45 and the full 2.0.0-rc.1 marker. The [packages](release-notes/v2.0.0-rc.1.md) are ad-hoc signed and unnotarized.

### 1.2.0-dev.38 试用范围 / Preview scope

外部计划复用窗口搜索的应用名、标题和独立编号。收到常见否定收尾或只有标点时，已开启的口令会保留输入并提示检查。取消新要求请按 Esc，暂停中解除补充口令请按 ⌘D。这些局部规则无法理解所有语言或否定方式。独立预览仍需相应系统权限。

The review card reuses the chooser’s bounded title and independent window number. The armed phrase parser holds common negative endings and punctuation-only requests locally. Check the original text before editing. The same guard applies before a paused task resumes. Window numbers and titles stay local. See [the validation record](validation/CODEX_REVIEW_AND_CUE_20261227.md).

### 1.2.0-dev.37 试用范围 / Preview scope

外部窗口按钮计划可在确认页勾选「确认后进小窗」。勾选不会确认计划，选项仅作用于当前审阅，收起后再次展开会清空。已派发的点击仍要核对目标。试验只涉及已有授权的独立测试宿主和自建窗口。

The compact progress choice starts unchecked and belongs to a single visible review. It never authorizes a click. Only a separately confirmed plan can open the strip for execution. Check the actual target after dispatch. Owned fixture results use a separately authorized host.

### 1.2.0-dev.36 试用范围 / Preview scope

已知步数时显示当前、已走过和待处理的步骤，保留数字与原有辅助功能文字。暂停后点击波形可打开空白补充框。按进度文字仍只展开，已有补充内容时不提供波形。独立应用不启动麦克风或自动恢复任务。

Known step counts use filled, outlined and thin segments alongside the original labels. The waveform on a parked writing task opens an empty note. It needs a new instruction and an explicit cue or a manual resume. Existing notes still open through the progress text.

### 1.2.0-dev.35 试用范围 / Preview scope

在正文没有选区、当前版本完整且要求框为空时，点「全文说一句」明确选择当前版本，自动提交后显示进度小窗。已有稿件仍须先勾选「分步完成」才会多次请求。Esc 取消等待，执行中停止会保留已完成的项目。只用于本机开发预览。

The explicit action binds one displayed version. A two-second cue leads to floating progress. Ordinary voice input and Return keep their original behavior. [Example and evidence](validation/CODEX_FULL_PHRASE_20261227.md).

### 1.2.0-dev.34 试用范围 / Preview scope

在文稿编号菜单选择“汇总文稿”，亲自勾选两至四份完整版本，检查本机预览，再新建独立原文。合计含分隔符最多 24 KiB。未选文稿、未发送要求和写作偏好保留在原处。创建不发送请求。此版为本机开发预览，正式安装说明不变。

Select two to four complete versions in the numbered menu. Review the local text, including separators, within 24 KiB. Creating the new draft preserves the original drafts and their instructions. Only a separate request sends the combined text to Codex. [Evidence](validation/CODEX_DRAFT_COLLECTION_20261227.md).

### 1.2.0-dev.33 试用范围 / Preview scope

空白文稿和练习区的提示旁可直接选择「说一句，进小窗」。系统听写或键入，保留回车手动提交和菜单。已有正文、输入、外部窗口和未处理的任务都不会借用这个入口。

Click One phrase in a blank draft or Practice. Automatic submission shows floating progress. The menu, manual Return and launch preferences remain independent.

### 1.2.0-dev.32 试用范围 / Preview scope

只在当前运行中的 Codex 任务已收起且原显示器和可用区域未变时，允许从 Quick 菜单找回小窗。过期摘要、暂停副本、旧停止与已用的恢复入口不授权后续任务。无新权限，无自动确认。

Quick can reopen a live hidden progress strip from the menu. It preserves the current plan and review deadline. Detached controls and stale task IDs cannot act on a newer job.

### 1.2.0-dev.31 试用范围 / Preview scope

改写选段后可对照两份全文，核对来源和高亮，再显式生成新版本。只在 Quick 的内存中合并，保留原文、选段、原稿要求和写作偏好。没有写回文件、剪贴板或其他窗口。旧摘要和暂停副本的问题仍需单独核验。

Review an excerpt in context, then add one local version with the approved replacement. Both documents stay open. No implicit save or second request. [Scope, known menu issues and evidence](validation/CODEX_EXCERPT_MERGE_20261227.md).

### 1.2.0-dev.30 试用范围 / Preview scope

在 Quick 的正文中按 ⇧⌘D 或点「选段说一句」，先显示独立新稿。口令稳定两秒后只提交选段和要求，自动显示进度小窗。原稿、未发要求和写法保留。仅选中文字时原有发送范围不变。未录音，未在真实听写或用户窗口测试。

Press ⇧⌘D in the Quick document body to preview an independent excerpt and wait for one cue. Automatic submission shows floating progress. Ordinary selection leaves the full-document submission scope in place. See [the local checks and limitations](validation/CODEX_EXCERPT_VOICE_20261227.md).

### 1.2.0-dev.29 试用范围 / Preview scope

大面板在新建任务、换步骤和重新展开时重新提供对应按钮，进度刷新保持当前按钮可用。口令和指代倒计时按原到期时刻刷新。已发出的操作仍可能完成。仅本机开发验证。

Reopening the palette or changing the offer invalidates old full-panel controls. A progress tick leaves the current Stop in place. Phrase and reference countdowns align to their original deadlines. This local preview cannot undo an already dispatched action.

### 1.2.0-dev.28 试用范围 / Preview scope

菜单栏的“停止当前任务”只接受当前任务对应的菜单项。分步写作进入“已暂停”后，等用户补充不再累加到执行时长。尚未覆盖大面板延迟动作，外部窗口请等后续版本。

Menu Stop is tied to the active task. Waiting for guidance is excluded from elapsed work time once writing has parked. The separate full-panel delay case is open at this checkpoint. Use only Practice and Draft until that case is fixed.

### 1.2.0-dev.27 试用范围 / Preview scope

选中 Quick 文稿的一段连续正文，点“选段新建”或在正文按 ⇧⌘N，得到本机独立新稿。原稿和要求保留。只划选不会缩小提交范围，须先核对独立新稿。未安装或发布。

Select one passage inside an idle Quick draft, then use New from Selection or ⇧⌘N. Verify the new draft before submitting. Selection alone retains the ordinary full-document scope. No clipboard or external text capture.

### 1.2.0-dev.26 试用范围 / Preview scope

图钉只对已有正文出现。每份文稿可显式设置一条单行要求，最多 512 个 UTF-8 字节。只存在内存中，提交该文稿时连同内容交给 Codex。检查正文、版本和显示的要求，预览不符就拒绝继续。未安装或发布。

One in-memory preference per open document. Each submission for that document can include it. The first turn checks that the selected version, displayed source, disclosure and preference still match before asking Codex. No automatic replay, installation or release.

### 1.2.0-dev.25 试用范围 / Preview scope

只有通过已暂停的小窗点开本次补充、并用口令自动继续时，才会尝试回到原来位置。手动继续、菜单栏展开、移动面板、更改偏好或超长提示保留大面板。实测使用本机登录的 Codex 和合成输入。真实听写、实体拖动和显示器切换未验。

A separated note cue can return to the moved floating panel. The same pause, screen and unmoved parent are required. The next prompt must fit before presentation. The note and document stay out of the strip. [Results](validation/CODEX_GUIDANCE_RETURN_20261227.md).

### 1.2.0-dev.24 试用范围 / Preview scope

写作已经暂停时，可在补充框开启一次 90 秒口令等待。补充内容加逗号和「继续执行」后等待两秒，只有同一任务和编辑器仍然有效才继续。再次按 ⌘D 取消等待，Esc 停止任务。已登录的 Codex 在自有面板完成两项固定材料，首项原文保留，第二项收到新要求。未实测真人听写或更改权限。

During a parked writing task, press ⌘D to accept one new note ending in a separated “resume now.” The two-second countdown, Stop and explicit Return share the existing task. Signed-in synthetic input passed. Live Dictation and native Save confirmation remain unverified. [Checks](validation/CODEX_SPOKEN_GUIDANCE_20261227.md).

### 1.2.0-dev.23 试用范围 / Preview scope

独立预览的菜单可让每个按钮步骤多留一秒。当前任务按提交时的设置运行。练习区在等待后核对按钮与步骤，外部操作仍需确认，20 秒期限不变。打开[实测记录](validation/CODEX_BUTTON_PREVIEW_20261227.md)核对实际 Codex 计划和已授权自有窗口的不同范围。

The optional preview adds one second before each button step. A real Codex plan ran on the local Practice counter with synthetic input. External validation used separate owned windows and a simulated planner. The signed-in preview itself reported no AX or screen recording access. No stable release changes.

### 1.2.0-dev.22 试用范围 / Preview scope

在写文稿面板按 ⌘O 选本机文本或 PNG，⌘S 另存可见版本，⌘N 保留这份并打开空白任务。按键只调用当前可用的按钮。文件选择前后都核对所选版本和正文的 UTF-8 字节。原生文件框打开和取消、模拟选择后的临时写入分别验证。详见[本机检查](validation/CODEX_DRAFT_KEYS_20261227.md)。

The active writing panel handles ⌘O, ⌘S and ⌘N through the corresponding buttons. Selection and exact displayed text must agree before asking for a destination and before writing. The native panels were opened and cancelled. An injected test choice exercised real writes in an isolated directory. Stable installation remains at the published release.

### 1.2.0-dev.21 试用范围 / Preview scope

在独立预览的空白文稿用回形针选择一张本机 PNG。识别期间可收起或停止，先在本机校对，再确认预览。只有明确提交才把所选文字和要求交给 Codex。[实测](validation/CODEX_IMAGE_TEXT_20261227.md)包括本机 Vision、合成输入和真实 Codex 摘要。未改权限、控制模式或安装状态。

Use the paperclip in an empty draft to select one local PNG. Review and edit the text on the Mac, then preview before a separate submission. No screenshot permission, image upload, automatic submission or path disclosure by the file importer. The signed-in test used only a generated bilingual fixture.

### 1.2.0-dev.20 试用范围 / Preview scope

菜单栏「这次说一句，显示进度小窗」仅对空白写作或练习区当前的一次等待有效。自动提交可显示小窗，手动提交留在主面板。原两项偏好不变。取消、失焦、切换目标和过期都使当前等待失效。[本机验证](validation/CODEX_ONE_PHRASE_20261227.md)包括真实 Codex 规划及自有计数器停止，输入为合成文字。

In the standalone preview, the one-time menu action arms the current empty draft or Practice. Only an eligible automatic submission shows floating progress. The two launch preferences, existing text, drafts and external approvals remain separate. The signed-in check used synthetic text in the built-in counter.

### 1.2.0-dev.19 试用范围 / Preview scope

普通 Codex 空白写作或练习的首次空回车只在本机填入和全选示例，可编辑、撤销和重做。再次明确提交后才交给模型。已有内容、外部操作、等待口令和分步选项不套用示例。保持本地快捷操作的原有预览流程。

Blank Return or a click on the example button fills a local example for an empty draft or Practice. Inspect it before submitting. The isolated comparison used a synthetic planner. A new live CLI request was unnecessary. [Evidence](validation/CODEX_EXAMPLE_PREVIEW_20261227.md).

### 1.2.0-dev.18 试用范围 / Preview scope

分步写作在规划时和非末项显示独立的暂停按钮。按下后先等待当前请求，显示已暂停再展开、补充、继续。保留进度和随时停止。最后一项、普通写作、练习区及外部目标都不提供此按钮。仅独立开发预览，未安装和发布。

Use Pause in the existing nonactivating window while planning an itemized draft or writing a nonfinal item. The current request may finish. Reopen to adjust and explicitly continue. No pause action for external windows or the last item. See the [local checks](validation/CODEX_COMPACT_PAUSE_20261227.md).

### 1.2.0-dev.17 试用范围 / Preview scope

独立预览增加了本次运行的菜单选项「口令自动提交后显示进度小窗」。勾选后再让空白文稿或练习区等待口令。自动提交后，完整面板收起，小窗显示进度和停止按钮。原有输入、已有文稿、回车或点击提交、外部操作及确认保留完整面板。仍可选择手动打开小窗。未安装或发布。

The standalone preview has a launch-only option to open floating progress for a fresh, empty draft or Practice task on automatic phrase submission. Check the cue before typing. Manual submissions, existing input and external approvals keep the full panel open. The signed-in Practice check used synthetic text in a private field editor. Microphone and Dictation were not exercised. See [verification](validation/CODEX_AUTO_COMPACT_20261227.md).

### 1.2.0-dev.16 试用范围 / Preview scope

空白文稿等待输入时，使用本地化开头词和原收尾口令，可以在一条要求中选择分步写作。保留两秒的提交前提示和最多 4 次请求上限。已有文稿需主动勾选，不能用分步写作口令操作外部窗口。实际打包应用经本机已登录 Codex 验证两项规划、收起后的进度和临时导出。未测真实麦克风或系统听写。

The local preview uses the existing writing runner. An armed empty draft recognizes an explicit leading mode phrase, shows a cancellable two-second countdown and submits the remaining instruction. The independent live check used synthetic editor input. [Evidence and limits](validation/CODEX_SPOKEN_STEPS_20261227.md).

### 1.2.0-dev.15 试用范围 / Preview scope

面板按 ⌘K 或点放大镜，按应用名、可用标题或完整编号搜索。仅在明确选用且重新核对可见窗口后切换，保留输入。选择不提交请求。目标窗口移动时拒绝旧结果，搜索词可用于手动刷新。已有授权的独立宿主在自有窗口通过 40 项。预览、系统权限与真实业务效果分别验证。

The preview uses a local window chooser and checks the selected number, process, app, raw title and bounds again. No model call, AX dispatch, global shortcut, or target activation is needed for selection. Title availability depends on macOS. [Scope and evidence](validation/CODEX_WINDOW_SEARCH_20261227.md).

### 1.2.0-dev.14 试用范围 / Preview scope

写文稿支持在本次运行内保留 5 份，每份至多 20 版。切换保留版本、未提交文字和保存状态。运行任务时不可切换。见[本机验证](validation/CODEX_DRAFT_SWITCHING_20261227.md)。

New Task keeps the current draft in memory for this launch. Switch between up to five drafts while idle. Use Save As before quitting. [Results](validation/CODEX_DRAFT_SWITCHING_20261227.md).

### 1.2.0-dev.13 试用范围 / Preview scope

运行中的 Codex 任务可按需缩到一个进度小窗。停止只作用于该任务。重新展开后可以查看已完成数量、保留的部分稿和派发提示。外部窗口确认仍需完整面板。见[本机实测](validation/CODEX_TASK_COMPACT_20261227.md)。

The standalone preview can show an active task in a floating panel with Stop, expand and hide actions. The compact view omits prompts and targets. Approval stays in the full panel. The live check uses the built-in Practice counter. [Evidence](validation/CODEX_TASK_COMPACT_20261227.md).

### 1.2.0-dev.12 试用范围 / Preview scope

单独预览提供本次运行有效的选项，唤起空白写文稿或练习区时等待 90 秒。回车与自动提交共用收尾解析。真实 Codex 给内置计数器规划四步，收起后逐项显示进度并完成。输入为合成文字，未调用麦克风或注册全局组合键。见[验证](validation/CODEX_TASK_SUMMON_20261227.md)。

The standalone preview offers an optional phrase on opening empty drafts or Practice. A live Codex plan ran four steps in the hidden counter. The test entered synthetic text in AppKit. The general release, permissions and shortcut defaults are unchanged.

### 1.2.0-dev.11 试用范围 / Preview scope

输入框支持常用编辑按键。执行中的任务要求可滚动、选择、复制。用户可把空闲时显示的整版正文复制到这台 Mac。键盘和复制由原生控件与独立粘贴板样本验证。未操作系统通用剪贴板。见[验证记录](validation/CODEX_TASK_EDITING_20261227.md)。

Use native editing shortcuts in the request and guidance fields. Scroll and select the submitted request while work runs. An explicit idle action copies the selected version to this Mac. Verification used private pasteboards and synthetic events. The last live Codex sample was dev.10.

### 1.2.0-dev.10 试用范围 / Preview scope

分步文稿可在规划或非末项发出暂停请求。完成这一步后等待，面板能补充对剩余内容的要求。继续不重做已完成项，停止仍可保留部分稿。包位于 `build/CodexTasks-dev.10`。

Request a pause from the panel or menu during planning or any nonfinal item. Adjust the remaining writing in the panel and resume explicitly. Completed text stays intact. Pauses are in memory only and never apply to external window actions.

### 1.2.0-dev.9 试用范围 / Preview scope

勾选分步完成后，只对本次提交生成 1–3 项文稿，至多四次文本请求。请求可含当前所选全文和已完成部分。停止、失败或超时保留已通过检查的完整项。未启用额外权限。当前开发包见 `build/CodexTasks-dev.9`。

For one submission, opt in to 1–3 ordered writing items. Up to four text requests can include the selected document and completed items. Stop, failure and timeout retain finished items as a single partial version. The existing button plan and permission checks still apply separately.

### 1.2.0-dev.8 试用范围 / Preview scope

在写文稿时粘贴、输入或拖入一段纯文本，先在本机预览。单次最多 24 KiB，提交任务才向 Codex 发送。原文可另存。见[本机证据](validation/CODEX_TEXT_ENTRY_20261227.md)。

Paste, type or drop one selection of plain text in Write a draft. Review up to 24 KiB locally before submitting to Codex. Entered and dropped originals can be saved separately. See [local editor and live task checks](validation/CODEX_TEXT_ENTRY_20261227.md).

### 1.2.0-dev.7 试用范围 / Preview scope

单独标出一个按钮后，20 秒内可在同一目标上说“点它”。练习区可直接运行，跨应用需重新核对窗口、按钮及新确认。⌘D 仅在 Codex 面板中切换本次收尾口令，听写由系统管理。独立包未获辅助功能或录屏权限。见[本机证据](validation/CODEX_FOLLOW_UP_20261227.md)。

After a single highlight, “Click it” is handled locally once within 20 seconds. External clicks require a new lookup and confirmation. ⌘D arms one suffix inside the Codex panel. Mac Dictation remains separate. See [live Practice and owned-window checks](validation/CODEX_FOLLOW_UP_20261227.md).

### 1.2.0-dev.6 试用范围 / Preview scope

在 `build/CodexTasks-dev.6/XYZLCU Quick.app`，工作区休眠或会话切出通知会撤销口令和外部窗口计划。20 秒确认预算包含系统睡眠，嵌入的核心会在派发前复核。保留此前结果，无法撤回已完成的操作。[验证与边界](validation/CODEX_WORKSPACE_20261227.md)。

The [native preview](validation/CODEX_WORKSPACE_20261227.md) rechecks the original review time in its helper. Workspace sleep and session changes disarm the suffix and stop further external steps. Drafts and Practice keep their normal deadlines.

### 1.2.0-dev.5 试用范围 / Preview scope

打开 `build/CodexTasks-dev.5/XYZLCU Quick.app`，在新的写文稿任务中点回形针，预览一份不超过 24 KiB 的本机 UTF-8 文件。提交后才把原文和要求交给 Codex。结果另存，支持从原文再提要求。[验证范围及限制](validation/CODEX_SOURCE_20261227.md)。

Use the paperclip in a new Write a draft task to preview a local UTF-8 text or Markdown document up to 24 KiB. Submit to share the displayed text and your request with Codex. Save the result separately or return to the original. See the [checks and limits](validation/CODEX_SOURCE_20261227.md).

### 1.2.0-dev.4 试用范围 / Preview scope

`build/CodexTasks-dev.4/XYZLCU Quick.app` 支持在同一个输入框中继续修改选中的文稿。只在提交后把该版全文与新要求交给 Codex。各版本分别保存。退出前给当前只读规划器留出最多 2.5 秒检查收尾，超时不能保证子进程已退出。[开发验证和限制](validation/CODEX_REVISIONS_20261227.md)。[上一版的后台状态与停止](validation/CODEX_ACTIVITY_20261227.md)继续适用。

Revise the selected draft in place. Submission shares that version's full text and the new instruction with Codex. Save versions separately. The app checks its disposable planner for up to 2.5 seconds on quit. A timeout leaves cleanup unconfirmed. See the [development checks and limits](validation/CODEX_REVISIONS_20261227.md) and [background task status](validation/CODEX_ACTIVITY_20261227.md).


### 1.2.0-dev.2 试用范围 / Preview scope

独立包 `build/CodexTasks/XYZLCU Quick.app` 打开后默认为 Codex 文稿模式。练习、写作和停止不依赖辅助功能。外部按钮计划会向已登录的 Codex 提供指令和最多 8 个按钮名。跨应用点击需要本次启动环境的辅助功能授权，并由用户确认完整计划。主程序安装与原有快捷操作预览保持独立。

The separate preview opens in Codex drafting mode. Practice, drafting and stop are available without Accessibility. A window plan shares the goal and up to eight button labels with the signed-in Codex CLI. External clicks require Accessibility in the launch context and user approval of the whole plan. Read the [acceptance results and limits](validation/CODEX_TASKS_20261227.md) before use.

### 1.2.0-dev.1 使用限制 / Usage limits

| 功能 / Feature | 简体中文 | English |
| --- | --- | --- |
| [快捷操作 / Quick Actions](validation/QUICK_ACTIONS_20261226.md) | 单独构建的 `XYZLCU Quick.app` 内置配套核心。可先在练习区试用，再选择可见窗口，预览后逐次确认。面板中的 OCR 只指示位置。Esc 可停止后续步骤，无法撤回已派发的操作。 | The separate preview bundles its own core. Try Practice or select a visible window and confirm each press after preview. Panel OCR only highlights text. Esc stops later steps and cannot undo a dispatched action. |
| MCP `locate` → `locate_click` | 固定 `window_id`。可用 `buttons` 列出部分建议，再用 `ax_only`、`exact`、`point` 预览。用户确认且 `canPress=true` 时，将本次 `match` 传给 `expect_match` 重新核对 AX 控件。另行读回结果，不重放不确定操作。 | Keep the same `window_id`. Use `buttons` for suggestions, then `ax_only`, `exact` and `point` for preview. With user approval and `canPress=true`, pass `match` as `expect_match` to recheck the AX control. Verify the effect separately. Never replay an uncertain action. |
| `checked-click` / `checked_click` | 按完整标签校验，纠偏时拒绝有歧义的同名候选。AX 未命中且未指定角色时才可能回退 OCR。AX 搜索不完整时停止。 | Checked clicks require the full label. Snapping refuses ambiguous matches. OCR fallback requires an AX miss without a role filter. Incomplete AX searches stop the operation. |
| [OCR](../codex.md#ocr-20261226) | 越界或裁剪失败返回 `OCR_INVALID_REGION`。截图沿用原等待机制。Vision 只用命令剩余时间，超时返回 `COMMAND_DEADLINE_EXPIRED`，尽力取消并丢弃迟到结果。同一进程上次识别尚未结束时，新识别请求可能返回 `OCR_RECOGNITION_BUSY`。 | Invalid regions and failed crops return `OCR_INVALID_REGION`. Capture retains its own wait. Vision uses the remaining command time. Expiry returns `COMMAND_DEADLINE_EXPIRED` and discards late results. Cancellation is best effort. An unfinished recognition in the same process can cause `OCR_RECOGNITION_BUSY`. |

### 历史核查 / Historical checks

RC5 was published at 2026-12-09T04:55:57Z. The audited main baseline 41da2a8f99dd791f9d1aec690882cc9ce804efbe includes the tagged core and subsequent Lab commits. At that historical baseline, core Sources, Package.swift, Tests, build.sh and scripts/install_pair.py matched the RC5 tag. The RC6 baseline was separately versioned and published at 2026-12-09T06:02:34Z. The RC5 and RC6 archives and tags are unchanged. Do not relabel the existing release artifact as a later main build.

M4 local development branch `codex/m4-ax-verification-20261209` extends the unpublished RC8 source without publishing or installing a candidate. The named text and ownership diagnostics are verified in owned native fixtures, but both WebKit multiline gates fail. [Local evidence](validation/M4_AX_VERIFICATION_20261209.md).

M4 local scoped press capability patch: 192 XCTest, native Debug/Release 9/9 each, bounded press/deep 8/8 and 9/9. Actual Safari toolbar read-only capability proves no advertised AXPress in that sample; not a Safari press fix or core release. [Evidence](validation/M4_AX_PRESS_CAPABILITY_20261209.md).

## Independent Safari Web Engine Lab

| Manifest version | State | Evidence |
| --- | --- | --- |
| 0.1.0 | Historical prototype | [Original lab](validation/SAFARI_WEB_ENGINE_LAB.md) |
| 0.1.1 | Historical independent verification candidate | [0.1.1](validation/SAFARI_WEB_ENGINE_0.1.1_20261209.md) |
| 0.1.2 | Historical native version checkpoint | [0.1.2](validation/SAFARI_WEB_ENGINE_0.1.2_20261209.md) |
| 0.1.3 / native 1.1.3 | Historical independent checkpoint | [0.1.3](validation/SAFARI_WEB_ENGINE_0.1.3_20261209.md), [main acceptance](validation/MAIN_INTEGRATION_20261209.md) |
| 0.1.4 / native 1.1.4 | Prior signed development candidate with actual Safari evidence | [Transport diagnostics and exact multiline evidence](validation/SAFARI_WEB_ENGINE_0.1.4_20261209.md) |
| 0.1.5 / native 1.1.5 | Current unsigned UI candidate | [64 actual packaged WebKit UI checks and screenshots](validation/UI_REFRESH_20261209.md); real Safari pending |
| 0.1.6 / native 1.1.6 | Local M4 unsigned receipt lifecycle branch, not main or installed | [40 routing, 9 policy, 15 real WebKit database/reload, 32 existing WebKit, 72 UI checks](validation/SAFARI_WEB_ENGINE_0.1.6_M4_RECEIPTS_20261209.md); actual Safari extension-origin lifecycle pending |
| 0.1.7 / native 1.1.7 | Local M4 unsigned binding lifecycle candidate | [Actual validation](validation/SAFARI_WEB_ENGINE_0.1.7_M4_BINDING_20261209.md); 9/9 binding, 34/34 owned DOM, 74/74 UI; live Safari pending |
| 0.1.8 / native 1.1.8 | Local M4 unsigned native contract candidate | [Actual validation](validation/SAFARI_WEB_ENGINE_0.1.8_M4_NATIVE_CONTRACT_20261209.md); 43/43 contract, 224 aggregate checks; live Safari pending |
| 0.1.9 / native 1.1.9 | Local M4 optional native receipt mirror candidate; default unsigned; explicit signed Debug mirror built | [254 checks](validation/SAFARI_WEB_ENGINE_0.1.9_M4_RECEIPT_MIRROR_20261209.md), [signed host group access](validation/SAFARI_WEB_ENGINE_0.1.9_M4_SIGNED_MIRROR_20261209.md); 2 registered versions; live identity/binding and extension publication pending |
| 0.1.10 / native 1.1.10 | Unified unsigned candidate | [Integrated validation](validation/UNIFIED_RC9_20261209.md); live Safari pending |

The Lab is opt-in and limited to explicitly authorized owned loopback fixtures. It is not bundled with the RC5 CLI release ZIP. A signed development build, a state query, and a live browser transaction are separate evidence. Existing production-site and permission boundaries remain unchanged.

## Historical RC5 baseline validation on M6-2

- GitHub release inventory and all eight fetched release tags checked; every tag is an ancestor of main. The RC1 source commit is also an ancestor.
- Downloaded the RC5 universal ZIP and SHA256SUMS; checksum matched. Archive SHA-256: 9735f0097b6e1f5caaaf9a174d1528a83676848db6a5cfed9bedeadd274fbde0. Both binaries contain arm64 and x86_64 and pass strict signature validation; installer matches main source. Ad-hoc signature validation is not notarization.
- Rebuilt the audited main source from a separate Git archive using the existing build script, without system installation. Both binaries contain both architectures, pass strict ad-hoc verification, and report 0.14.2-rc.5. The isolated core selftest reports 110 checks, including 13 screenshot regression checks, and ok:true.
- The immediately preceding main acceptance on identical core and Lab source passed 175 XCTest, 8 state-policy checks, 21 mock routing checks, 27 owned WebKit checks, and an unsigned Lab 0.1.3/native 1.1.3 build. See [main integration](validation/MAIN_INTEGRATION_20261209.md). Those are previous results, not newly rerun GUI tests.
- New read-only baseline verifier checks committed C/Swift version agreement, local release-tag ancestry, Lab manifest version, and equality of core release inputs with the matching tag. It passes the current baseline and rejects the old RC4 ref when RC5 is present.

## RC6 validation

See the [RC6 evidence report](validation/RELEASE_0.14.2_RC6.md) for actual new build, unit, native ListView and transport results. The required ColumnView attempt failed coverage rather than claiming a pass. RC6 has subsequently been published as a pre-release; [distribution verification](validation/RELEASE_0.14.2_RC6_DISTRIBUTION.md) covers the re-downloaded package, 10 archive rejection cases and isolated installer regression. All nine fetched release tags are retained; stable 0.14.1 and independent Lab 0.1.3 remain unchanged.

## RC7 source validation

See the [RC7 acceptance report](validation/RELEASE_0.14.2_RC7.md). The checked source retains schema 1, the existing scheduler admission and recovery policy, and the same independent Safari Lab. Native scheduler Debug/Release checks each passed 38/38; stable gates below remain open.

## Safari Lab 0.1.4 validation

RC7 AXValue and AXSelectedText multiline failures reproduced on M6-2. Signed Lab 0.1.4 passed 31 mocked routing, 32 real hidden WebKit and 8 state-policy checks. Four enabled-state reads and one native callback succeeded. Subsequent authorized live acceptance verified the actual Safari nonce, one exact LF multiline write and independent readback on a selected visible owned tab while ChatGPT remained foreground. A subsequent real hidden-tab mutation and decoy isolation passed independent page evidence; the popup later had no connection, binding or receipt, so distinct verifyText was not dispatched. Complete hidden-tab and production-site acceptance remain outstanding. [Evidence](validation/SAFARI_WEB_ENGINE_0.1.4_20261209.md).

## Remaining gates / 未关闭验收

| Area | Status |
| --- | --- |
| Integrated multi-column native file panel | Earlier branch evidence exists; integrated ColumnView and explicit item-open acceptance remain outstanding |
| AX multiline text | Independent RC5 fixture failed both AXValue and AXSelectedText acceptance |
| Safari Lab registration | Earlier 0.1.3 observation: 7/12 enabled, 5/12 unknown; not a complete registration fix |
| Safari live native transport and authorized inactive-tab readback | Selected-tab transport/write/readback verified; hidden-tab independent page write and isolation verified, receipt/connection lifecycle and distinct readback outstanding |
| Real launchd AX, long-duration mixed workload, Intel hardware runtime, notarization | Outstanding for full release acceptance |

## Formal release review / 正式发行复核 — 2026-12-09

HOLD. Current core and published RC7 source match; both GitHub assets were re-downloaded and verified, with 10/10 malformed archive cases rejected. Stable 0.14.1 remains Latest; no new stable tag or asset, no installed upgrade. The native AX multiline failure and hidden-tab receipt/readback gap remain explicit. The owner-supplied M6-1 regression is corroboration, not a new independently run test. See [stable release readiness and publication checklist](validation/STABLE_RELEASE_READINESS_20261209.md).

## UI candidate update / UI 候选更新 — 2026-12-09

Core RC8 and independent Lab 0.1.5 are new source candidates. The scoped UI validation is documented separately; RC7 remains the published pre-release and 0.14.1 remains Latest. Existing stable gate review is historical for RC7; its unresolved areas remain open. Neither UI changes nor screenshot fixtures prove hidden-tab lifecycle repair. [UI evidence](validation/UI_REFRESH_20261209.md).

## Ongoing integration rule / 后续维护

After obtaining the intended refs, run from the repository root:

    python3 -B scripts/verify_candidate_baseline.py

The verifier reads committed Git content and locally available tags; it does not fetch, install, write to a live app, or determine GitHub release publication. Use full history. Independently check remote refs and release metadata before describing a release as published. The matching-tag check prevents silently changing core release inputs while retaining an already-tagged version. New core functionality requires a distinct reviewed candidate version; Lab versions remain independent. Keep original release tags, artifacts and historical evidence intact. Main source integration alone is not release approval.
