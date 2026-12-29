<div align="center">

# XYZLCU

**高速、后台优先的 macOS 本地计算机操控引擎（CLI + MCP + 菜单栏 Agent）**

[![Release](https://img.shields.io/badge/release-v1.1.7-2563eb?style=flat-square)](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.7)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal%20(arm64%20%7C%20x86__64)-111827?style=flat-square&logo=apple)](https://github.com/brandy2015/XYZLCU/releases/latest)
[![Swift & C](https://img.shields.io/badge/Swift%20%26%20C-native-F05138?style=flat-square&logo=swift&logoColor=white)](Sources/)
[![MCP](https://img.shields.io/badge/MCP-stdio%20tools-10b981?style=flat-square)](docs/validation/MCP_DOCTOR.md)
[![i18n](https://img.shields.io/badge/i18n-12%20Languages%20%2B%20RTL-6366f1?style=flat-square)](Integrations/AgentControlCenter/Resources/)
[![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)](LICENSE)

<p>
<a href="README.md">English</a> · <strong>简体中文</strong> · <a href="docs/i18n/README.zh-Hant.md">繁體中文</a> · <a href="docs/i18n/README.ja.md">日本語</a> · <a href="docs/i18n/README.ko.md">한국어</a> · <a href="docs/i18n/README.de.md">Deutsch</a> · <a href="docs/i18n/README.fr.md">Français</a> · <a href="docs/i18n/README.es.md">Español</a> · <a href="docs/i18n/README.pt-BR.md">Português (Brasil)</a> · <a href="docs/i18n/README.it.md">Italiano</a> · <a href="docs/i18n/README.ru.md">Русский</a> · <a href="docs/i18n/README.ar.md">العربية</a>
</p>

</div>

---

**XYZLCU** 让终端或支持 Model Context Protocol（MCP）的客户端（如 **Codex**、**Claude**、**Cursor**）在后台读取并操作指定的 macOS 窗口，同时你可以在其他应用里继续自由使用鼠标和键盘。支持 **macOS 13+**（Universal 通用架构 `arm64` + `x86_64`）。

> **12 月 29 日开发分支** · [查看新增功能、复测方法和已知限制](docs/validation/PEER_UPDATES_20261229.md)。下方安装链接仍指向已发布版本。

## 在 XYZLCU 中使用 Codex

**RC3 预发布版** · 从菜单栏选择 **XYZLCU → 登录时自动启动**。如菜单提示「系统设置」，在「登录时打开」中用 + 添加 XYZLCU，用 − 移除。识别到登录启动时只显示菜单栏图标，手动打开仍显示任务面板。[验证范围与使用说明](docs/validation/LOGIN_ITEM_20261228.md)

**[v2.0.0-rc.3 预发布版](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.3)** · [下载通用 ZIP](https://github.com/brandy2015/XYZLCU/releases/download/v2.0.0-rc.3/xyzlcu-v2.0.0-rc.3-macos-universal.zip) · [SHA256SUMS](https://github.com/brandy2015/XYZLCU/releases/download/v2.0.0-rc.3/SHA256SUMS)

解压后将 **XYZLCU.app** 移到“应用程序”。打开 **XYZLCU.app** 直接进入**写文稿**。收起后，在 Spotlight 搜索 XYZLCU 或从菜单栏选 **Codex 任务**。菜单栏可看进度、**停止当前任务**，快捷键、口令和权限状态集中在**任务设置**里。[构建与实测](docs/validation/XYZLCU_UNIFIED_20261227.md)。

从 RC2 起，Codex 任务与操作中心共用主应用，不再单独发布 Quick。通用包自带任务核心，也包含 CLI 和 MCP。替换前请保存文稿并退出旧版。预发布构建使用 ad-hoc 签名，未公证。[迁移与校验](docs/release-notes/v2.0.0-rc.3.md) · [稳定版 v1.1.7](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.7)。

**想说完就看进度**　在空白文稿点 **说一句，进小窗**。看到倒计时后，用系统听写或键入“分步完成，写一份评审邀请和一份会后清单，开始执行”。两秒内可按 Esc 取消。自动提交后点小窗红色按钮停止，点进度文字看详情。只对这次生效。在空白练习区可以改说“请先清零，再帮我加三次，开始执行”。

<img src="docs/assets/codex-phrase-button-zh-hans.png" alt="空白写文稿面板，提示旁有说一句进小窗按钮" width="430" />

空回车只在本机填入示例，选中文字可直接改写，再按回车才发送。也可直接输入“帮我拟一份周会提纲和三项会后任务”，按回车。面板先显示提纲，再给出可选择的正文。接着说或键入“再短一点，保留三项行动”。提交时会把选中的文稿和这次要求交给 Codex。顶部可换回旧稿，点**另存为**保存所选版本。

<img src="docs/assets/codex-tasks-zh-hans.png" alt="练习中显示四步计划，正在执行第 3 步。面板右下角可停止后续步骤。" width="588" />

<img src="docs/assets/codex-strip-paused-zh-hans.png" alt="写作暂停在 1/3，点波形补充要求或点红色停止按钮" width="324" />

- **分步完成**　在写文稿时勾选一次，输入“为周五评审写一份邀请和一份会后清单”。Codex 先列出 1–3 项，逐项完成。收起面板仍可看进度，停止后可另存已完成的部分。最多 4 次请求，每次可含当前所选全文和已完成的内容。
- **中途补一句**　分步写作时点小窗红色停止旁的暂停键、面板的**暂停并补充**，或在菜单栏选**本步完成后暂停**。显示已暂停后展开任务。输入“后面的每项只写两行”，按回车继续。只影响剩余项目，已完成的正文会保留。
- **编辑和复制**　任务框和补充要求支持 ⌘A、⌘C、⌘X、⌘V 和撤销、重做。执行中可滚动查看原要求。文稿完成或停止后，点版本旁的复制按钮可把整版正文放入这台 Mac 的剪贴板，替换原有内容。
- **整理现有文字**　把选中的文字拖入蓝色区域，或点该区域手动粘贴，再按 **⌘↩** 本机预览。也可点回形针选择本机 UTF-8 文本或 Markdown。原文上限 24 KiB。核对后输入“列出负责人和截止日”。提交才会把原文全文和要求交给 Codex。结果可另存为新文件。
- **唤起后直接说**　在**任务设置**里勾选**唤起空白任务时等「开始执行」**。下次选 **Codex 任务**，或用已启用的 **⌃⇧Space** 打开空白写作或练习，看到倒计时后用系统听写或打字。90 秒内以“开始执行”收尾即可提交。只在本次运行有效。
- **一句话提交**　选**练习区**，点输入框右边的波形按钮，再用已启用的 [Mac 听写](https://support.apple.com/zh-cn/guide/mac-help/mh40584/27/mac/27)说“请先清零，再帮我加三次，开始执行”。中文界面的收尾口令为“开始执行”，每次只提交一条。也可直接打字按回车。
- **接着说“点它”**　在练习区问“加一按钮在哪里？请标出位置。”只标出一个按钮后，20 秒内输入“点它”并按回车。也可在 Codex 面板按 **⌘D**，用系统听写说“点它，开始执行”。操作其他应用需重新确认。
- **悬浮看进度**　任务运行时点 × 旁边的双矩形按钮，可在其他工作上方看进度。点文字展开，点红色**停止**取消后续步骤。× 只收起小窗。
- **保留文稿再开新任务**　写完或预览原文后点**新任务**，通过左上角带编号的文稿图标切回。一次可保留 5 份，只存在本次运行的内存里，退出前请另存需要的版本。
- **找窗口**　在任务面板按 **⌘K** 或点窗口旁的放大镜。输入应用名、可见标题中的词或完整编号（如 `#123`），按 ↑↓ 选一行，回车选用。刚才的要求会保留，选窗口不会提交任务或点击按钮。
- **一句话分步写作**　在空白文稿按 **⌘D**，用系统听写或打字输入“分步完成，写一份邀请和一份清单，开始执行”。看到两秒倒计时后，按 Esc 可保留原话并取消。最多发起 4 次 Codex 请求。已有文稿需先勾选**分步完成**。
- **说完自动显示小窗**　**任务设置**里勾选**口令自动提交后显示进度小窗**，再让空白文稿或练习区等待一次口令。自动提交后可以边做别的事边看进度，随时点停止。回车与手动提交仍保留完整面板。选项仅本次运行有效。
- **把截图整理成待办**　在空白文稿点回形针，选一张本机 PNG（最多 8 MiB）。校对或删改识别出的文字，点**本机预览**。再输入“按负责人和日期整理成待办清单”并提交。Codex 收到文字和要求，图片留在本机。
- **键盘操作**　在写文稿面板，空白时按 **⌘O** 选本机文本或 PNG。显示正文后按 **⌘S** 另存为新文件，按 **⌘N** 保留文稿和没发出的要求，开一份空白任务。点左上角带编号的文稿按钮切回。
- **多留一秒按停止**　在**任务设置**里勾选**按钮预览多留 1 秒**，再提交练习或窗口按钮任务。小窗会显示正在预览的步骤。修改只影响之后提交的任务，退出重置。文稿处理速度和确认时限不变。
- **补充后自动继续**　分步写作已暂停时，展开面板，按补充框旁的 **⌘D**。用系统听写或键入“后面每项写两行，继续执行”。从已暂停的小窗展开时，说完会回到原来的位置。两秒内再按 ⌘D 保持暂停，按回车手动继续并保留大面板，按 Esc 停止任务。
- **同一份稿子不用反复交代写法**　看到正文后点波形旁的图钉，输入“先给结论，每句尽量短”，点**应用**。这份文稿的不同版本共用这条要求，提交时随正文发给 Codex。点图钉可修改或移除，关闭本稿或退出后清除。
- **只处理其中一段**　在正文中选中一段连续文字，点**选段新建**，或在正文有焦点时按 **⇧⌘N**。先核对新稿再发任务。只划选、没新建时，提交范围仍是当前全文。
- **停下眼前这一项**　菜单栏会核对任务，上一项的停止动作不会误停新任务。分步写作点暂停后，正在生成的内容仍计时，到「已暂停」时才扣除等你补充的时间。
- **看准当前步骤再确认**　换任务或重开面板后，重新核对显示的计划。旧按钮不能替新任务按确认、下一步、暂停、继续或停止。
- **选一段就能说要求**　在 XYZLCU 文稿中选中文字，按 **⇧⌘D**，核对新稿内容，输入或用系统听写说“改成一句提醒，开始执行”。两秒内可按 Esc 取消。只把选段和要求发给 Codex，自动显示进度小窗。[本机步骤与实测](docs/validation/CODEX_EXCERPT_VOICE_20261227.md)。
- **把改写放回原稿**　选段改写完成后点**对照原稿**，核对前后文和两处高亮，点**生成新版本**。只在 XYZLCU 里合并，保留旧稿和独立的选段，不改原文件。[查看效果](docs/validation/CODEX_EXCERPT_MERGE_20261227.md)。
- **找回小窗**　执行时关掉小窗或收起面板，从菜单栏选 **显示悬浮进度**。只恢复当前任务的小窗，待确认的倒计时继续。选摘要可展开详情。[验证记录](docs/validation/CODEX_RESTORE_PROGRESS_20261227.md)。
- **从主面板直接开始**　空白文稿和练习区都有 **说一句，进小窗**。只等这一次，不改唤起偏好。按回车仍留在原面板。外部窗口和已有稿件不显示该按钮。[操作图](docs/validation/CODEX_PANEL_PHRASE_20261227.md)。
- **汇总几份材料**　打开两份文稿，点左上角文稿编号，选 **汇总文稿**。勾选要用的正文，核对预览，点 **新建汇总稿**。原稿和各自的要求保留。新稿在本机，提交时才会把新稿全文和这次要求发给 Codex。[示例和实测](docs/validation/CODEX_DRAFT_COLLECTION_20261227.md)。
- **全文说一句**　核对当前原文、汇总稿或改写版本，取消正文选区并留空要求。想让 Codex 先规划就勾选 **分步完成**，再点 **全文说一句**，说或键入“按日期列两项待办，开始执行”。两秒内按 Esc 可取消，自动提交后进入小窗。分步模式最多 4 次请求，可包含全文和先前结果。[操作和验证](docs/validation/CODEX_FULL_PHRASE_20261227.md)。
- **看清每一步**　小窗里的实心段表示已走过，空心框表示当前，细线表示待处理。分步写作暂停且没有补充内容时，点波形就可以输入“清单只写两行，继续执行”。[查看进度和暂停验证](docs/validation/CODEX_PROGRESS_STEPS_20261227.md)。
- **确认后进小窗**　选定外部窗口，看到按钮计划后可勾选 **确认后进小窗**。请先核对目标和每一步，再点 **确认计划**。勾选只影响这次显示，收起后会清空。已派发的点击需要回到原窗口核对。[临时双窗口验证](docs/validation/CODEX_APPROVAL_PROGRESS_20261227.md)。
- **核对口令与窗口**　开启口令后，“先不要开始执行”等常见否定结尾会留在输入框。取消新要求请按 Esc，解除补充口令请按 ⌘D。外部按钮计划上方单独显示窗口编号，请与 ⌘K 选中的编号核对。[示例和实测](docs/validation/CODEX_REVIEW_AND_CUE_20261227.md)
- **小窗放在顺手的位置**　把进度小窗拖到一边，点文字展开计划。回到这项任务的小窗时，它会留在原处。移动完整面板或开始新任务后，位置重新计算。[2.0 RC1 版本说明](docs/RELEASE_NOTES_2.0.0_RC1.md)。
- **后台运行**　点 × 收起，菜单栏显示时间或步数。点任务摘要可回到面板。收起时产生的结果会保留标记，✓ 表示文稿或练习完成，↗ 表示点击已派发，■ 表示已停止，! 提醒打开核查。
- **随时停止**　可在面板按 Esc、点**停止**或在菜单栏选**停止当前任务**。也可在**任务设置**中勾选**本次启用任务停止快捷键**，任务期间按 **⌃⇧.**。停止会阻止后续步骤，已派发的点击无法撤回。
- **指定应用窗口**　选定可见窗口后，提交会向本机已登录的 ChatGPT 内置 Codex CLI 提供指令和最多 8 个按钮名，可能经网络处理。请勿输入密码或敏感内容。点击前须核对整份计划并确认一次。最多 6 步，逐步核验窗口及按钮，结果需在目标应用确认。

[2.0 RC1 验证](docs/validation/XYZLCU_2_0_0_RC1_20261227.md) · [从源码构建与试用](docs/AGENT_QUICKSTART.zh-CN.md) · [GitHub 参考与复用决定](docs/CODEX_REUSE.zh-CN.md) · [任务验证](docs/validation/CODEX_TASKS_20261227.md) · [菜单与停止验证](docs/validation/CODEX_ACTIVITY_20261227.md) · [续改与退出验证](docs/validation/CODEX_REVISIONS_20261227.md) · [原文与导出验证](docs/validation/CODEX_SOURCE_20261227.md) · [休眠与停止验证](docs/validation/CODEX_WORKSPACE_20261227.md) · [按钮跟进验证](docs/validation/CODEX_FOLLOW_UP_20261227.md) · [直接输入原文](docs/validation/CODEX_TEXT_ENTRY_20261227.md) · [分步写作验证](docs/validation/CODEX_WRITING_STEPS_20261227.md) · [暂停与补充验证](docs/validation/CODEX_WRITING_PAUSE_20261227.md) · [编辑和复制验证](docs/validation/CODEX_TASK_EDITING_20261227.md) · [唤起验证](docs/validation/CODEX_TASK_SUMMON_20261227.md) · [悬浮进度验证](docs/validation/CODEX_TASK_COMPACT_20261227.md) · [切换文稿验证](docs/validation/CODEX_DRAFT_SWITCHING_20261227.md) · [本机窗口搜索验证](docs/validation/CODEX_WINDOW_SEARCH_20261227.md) · [一句话分步写作验证](docs/validation/CODEX_SPOKEN_STEPS_20261227.md) · [自动小窗验证](docs/validation/CODEX_AUTO_COMPACT_20261227.md) · [小窗暂停验证](docs/validation/CODEX_COMPACT_PAUSE_20261227.md) · [示例预览验证](docs/validation/CODEX_EXAMPLE_PREVIEW_20261227.md) · [单次入口与过期](docs/validation/CODEX_ONE_PHRASE_20261227.md) · [图片文字校对](docs/validation/CODEX_IMAGE_TEXT_20261227.md) · [文稿快捷键与另存检查](docs/validation/CODEX_DRAFT_KEYS_20261227.md) · [预览时停止](docs/validation/CODEX_BUTTON_PREVIEW_20261227.md) · [暂停补充验证](docs/validation/CODEX_SPOKEN_GUIDANCE_20261227.md) · [恢复小窗](docs/validation/CODEX_GUIDANCE_RETURN_20261227.md) · [本稿要求和正文核对](docs/validation/CODEX_WRITING_STYLE_20261227.md) · [选段范围](docs/validation/CODEX_DRAFT_EXCERPT_20261227.md) · [停止与计时核验](docs/validation/CODEX_STOP_AND_TIME_20261227.md) · [面板操作与倒计时](docs/validation/CODEX_PANEL_ACTIONS_20261227.md) · [选段说一句](docs/validation/CODEX_EXCERPT_VOICE_20261227.md) · [选段改写和本地合并](docs/validation/CODEX_EXCERPT_MERGE_20261227.md) · [找回进度验证](docs/validation/CODEX_RESTORE_PROGRESS_20261227.md) · [面板口令验证](docs/validation/CODEX_PANEL_PHRASE_20261227.md) · [多稿汇总](docs/validation/CODEX_DRAFT_COLLECTION_20261227.md) · [全文说一句](docs/validation/CODEX_FULL_PHRASE_20261227.md) · [分步进度验证](docs/validation/CODEX_PROGRESS_STEPS_20261227.md) · [确认后进小窗验证](docs/validation/CODEX_APPROVAL_PROGRESS_20261227.md) · [窗口编号和口令检查](docs/validation/CODEX_REVIEW_AND_CUE_20261227.md)

## 快捷操作 · 离线模式

在同一面板切到**快捷操作**即可使用本机语法和逐步确认。收起后从菜单栏选 **XYZLCU → Codex 任务** 重开面板，或在**任务设置**里为本次运行启用 **⌃⇧Space**。

<img src="docs/assets/quick-actions-zh-hans.png" alt="练习区第 1 步。加一按钮已高亮，等待确认。" width="588" />

1. **先试一次**　输入框留空按回车，看到「加一」高亮后按 **⌘↩**。再按回车预览「归零」，按 **⌘↩** 确认。计数应为 0 → 1 → 0。
2. **换成自己的窗口**　从顶部「练习区」菜单选一个可见窗口。留空按回车查看按钮，或键入「点击导出」「保存在哪里」等短句。可使用已启用的 [Mac 系统听写](https://support.apple.com/zh-cn/guide/mac-help/mh40584/27/mac/27)。默认通过辅助功能查找，按需勾选 OCR 仅用于定位。
3. **核对再操作**　选按钮会先高亮。每次点击都需在 20 秒内确认，窗口或目标变化时重新查找。**Esc** 停止后续步骤，已发出的点击无法撤回。请到目标窗口核对结果。

在开发源码根目录运行以下命令构建尚未发布的 2.0.0-dev.2026122901。第二条只生成 `build/XYZLCU-2.0.0-dev.2026122901/XYZLCU-2.0.0-dev.2026122901.zip`，再次构建时可传入新的绝对输出目录。压缩包内的主程序自带任务核心，使用 ad-hoc 签名、未公证。构建过程不会安装应用。详见[入门指南](docs/AGENT_QUICKSTART.zh-CN.md)和[本机操作验证](docs/validation/QUICK_ACTIONS_20261226.md)。

```sh
XYZLCU_ADHOC=1 XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_xyzlcu.sh
```

## 界面预览 — `XYZLCU.app` (v1.1.7)

全新设计的 **XYZLCU** 菜单栏控制中心提供原生卡片式**就绪检查**窗口、只读权限与 MCP 诊断、一键注册 Codex MCP、实时延迟监控，以及 **12 国原生语言**（含完整阿拉伯语 RTL 从右到左镜像排版）与菜单栏即时切换。

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/assets/agent-readiness-en.png" alt="XYZLCU 就绪检查（英文）" width="100%" /><br />
      <sub><b>English</b> — Readiness Check (All Ready)</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/agent-readiness-zh-hans.png" alt="XYZLCU 就绪检查（简体中文）" width="100%" /><br />
      <sub><b>简体中文</b> — 就绪检查与一键配置</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/agent-readiness-ar-rtl.png" alt="XYZLCU 就绪检查（阿拉伯语 RTL）" width="100%" /><br />
      <sub><b>العربية (RTL)</b> — 完整从右到左镜像排版</sub>
    </td>
  </tr>
</table>

## 核心能力

| 模块 | 特性亮点 |
| --- | --- |
| **main · 2.0.0-dev.2026122901** | 开发构建 50，未发布。合并 RC5、受保护的控件编号、增量观察与单次 OCR。[合并验证](docs/validation/MAIN_MERGE_20261229.md) |
| **Safari · RC5** | 本地 RC5（49，未发布）支持在已绑定窗口按网页正文等待，核对按钮标题后只点击一次。截图预检和实际窗口验证分开报告。 [验证与限制](docs/validation/SAFARI_WEB_RC5_20261229.md) |
| **用户接管 · 本地 RC4，未发布** | 后台拖动过程中开始拖窗，工具会让出操作权。任务移动过共享指针后，在显式等待时点击、打字或滚动也可中止后续步骤。拖动中遇到屏幕布局变化，松手后会重新安放面板。粘贴恢复前会检查是否有新复制的内容。[复现、验证与限制](docs/validation/SKYDIVE_HANDOFF_RC4_20261229.md) |
| **窗口拖动 · 本地开发** | 拖住顶部短横条或应用图标移动任务面板，拖住进度图标移动小窗。本地模式折叠后，在同一屏幕重开一次可保留位置。按住鼠标时，新发起的模拟鼠标操作和鼠标回放会让出指针。[起拖对照](docs/validation/WINDOW_DRAG_20261228.md) · [并发拖动、超时和限制](docs/validation/WINDOW_DRAG_20261229.md) |
| **停靠与接管 · 本地开发** | 拖到屏幕顶部左侧、居中或右侧附近松手即可停靠。按住 ⌥ 自由移动，也可右键拖动区直接选位置。Codex 模式下，X 收起面板，停止按钮结束当前任务。监听生效时，1 秒内分两次按下 Esc 可请求紧急停止。即使开了 `--continue-on-error`，队列也会在下一个检查点停止。[验证、限制与恢复](docs/validation/SKYDIVE_TAKEOVER_20261229.md) |
| **窗口听写 · 本地开发** | [授权预检与实测记录](docs/validation/VOICE_CHROME_20261228.md)。外部窗口在开启一句话提交和提交前核对辅助功能权限。[编号操作修复](docs/validation/VOICE_CHROME_20261228.md#chrome)已在独立 Chrome 页面实测。[安装版 RC3](docs/validation/VOICE_CHROME_20261228.md#rc3-live) 已用测试文字完成规划、确认与 Chrome 点击。真人听写待接入麦克风。 |
| **登录时自动启动 · RC3 预发布版** | [菜单栏自选开关](docs/validation/LOGIN_ITEM_20261228.md)读取系统状态，不自动注册或执行 Codex 任务。实测临时签名包无法读取状态时提供系统设置入口。 |
| **防止误用旧编号 · 开发分支** | 专注窗口内使用 `observe --guard-refs` 或 MCP `guard_refs=true`。再次编号或尝试写入后原编号失效，控件换名也会拒绝。[用法和双窗口实测](docs/validation/PEER_UPDATES_20261229.md#guarded) |
| **增量读取 · 开发分支** | 专注窗口先用 `observe --delta`，再加 `--since TOKEN`，只传有变化的行和控件。读取不完整会废止比较基准。[用法和实测](docs/validation/PEER_UPDATES_20261229.md#delta) |
| **只看控件 · 开发分支** | `observe --controls-only --hints` 跳过字段值和静态文本，为同名或空名控件标明位置。仍显示应用、窗口和控件名称。[读取计数实测](docs/validation/PEER_UPDATES_20261229.md#labels) |
| **操作后回读 · 开发分支** | `observe --guard-refs --delta` 之后，`act --observe` 可带回同一窗口的变化，单列控件身份、接口返回值和字段匹配结果。[回执和实测](docs/validation/PEER_UPDATES_20261229.md#after) |
| **只读核对文字 · 开发分支** | MCP `verify_text` 或 `value --ref REF --equals -- TEXT` 连读三次，返回匹配、不同或读取中变化，不回传双方文本。[用法和实测](docs/validation/PEER_UPDATES_20261229.md#check) |
| **应用菜单 · 开发分支** | `menu --inspect` 只读目标菜单项，`--exact` 区分“打开”和“打开…”。禁用或可用状态不明时拒绝按下。[标记回读和实测](docs/validation/PEER_UPDATES_20261229.md#menu) |
| **菜单快捷键预检 · 开发分支** | `menu --inspect --shortcut cmd+s` 查询唯一绑定及禁用状态。后续发现重复或遍历不完整就拒绝按下。[用法和实测](docs/validation/PEER_UPDATES_20261229.md#shortcut) |
| **升级诊断 · 开发分支** | 菜单用本地化分类或退出码说明失败。`update --check --json` 单独报告缓存写入结果 `cacheWrite`。[离线实测](docs/validation/PEER_UPDATES_20261229.md#upgrade) |
| **等待专注窗口变化 · 开发分支** | `observe --delta --since TOKEN --wait-change-ms 800` 等待同一观察范围变化。MCP 使用 `wait_change_ms`。[示例及边界](docs/validation/PEER_UPDATES_20261229.md#wait) |
| **窗口内的短语识别 · 开发分支** | `ocr --join-lines` 合并同排近邻文字供只读查询。`--fast --lang en-US` 选用本机支持的快速识别。[验收与进程限制](docs/validation/PEER_UPDATES_20261229.md#ocr) |
| **MCP 结构化读取 · 开发分支** | 协商为 `2025-06-18` 后，`focus_status`、`verify_text` 同时返回校验过的 JSON 对象和原有文本。[客户端测试](docs/validation/PEER_UPDATES_20261229.md#mcp) |
| **历史分支构建** | `2.0.0-dev.20261229` · 构建号 48。开发客户端遇到其他版本时保留原有守护进程。[构建检查](docs/validation/PEER_UPDATES_20261229.md#build) |
| **分支开发 · Codex 注册** | 确认命令后追加配置，保留已有项。并发保存会被拦截，写入后核对配置与备份。[52 个隔离用例](docs/validation/PEER_UPDATES_20261229.md#registration) |
| **分支开发 · 多客户端共用截图进程** | 选用 `XYZLCU_DAEMON=1` 后，MCP 工具要求同版服务可用。异常版本回包不会触发本地重放。[路由验证与跨进程超时限制](docs/validation/PEER_UPDATES_20261229.md#strict) |
| **分支开发 · 控件标签** | 空白标题改用描述或标识。转义换行和方向控制符，每个控件保留一行。[原生与多语言测试](docs/validation/PEER_UPDATES_20261229.md#quoted) |
| **分支开发 · MCP 参数** | 首行索引为 `0`。工具声明补全分页、滚动、带代次引用和观察令牌限制。[两代 SDK 验证](docs/validation/PEER_UPDATES_20261229.md#schema) |
| **分支开发 · 本地服务** | 最多接纳 4 个连接，同时发送 2 份回复。慢连接让出命令队列，窗口操作仍串行执行。[慢连接验证](docs/validation/PEER_UPDATES_20261229.md#peers) |
| **常驻守护与批处理** | 常驻守护进程（`xyzlcu serve`）、`batch` 与本机 `plan`（MCP `run_plan`，含等待与断言），以及五档速度预设（`normal` / `fast` / `turbo` / `instant` / `hyper`）。 |
| **真正后台操控** | 基于辅助功能 API 的无前景 `type` / `key` / 选择器或坐标 `click` / `scroll` / `drag` / `stroke --background`，可选 `--unminimize-restore` 自动恢复最小化窗口并还原。 |
| **XYZLCU.app · RC2 预发布版** | [主应用整合](docs/validation/XYZLCU_UNIFIED_20261227.md)包括操作中心、Codex 写作、后台进度和停止。[通用 ZIP](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.2)含内置核心与命令行工具。 |
| **Codex 任务 · 已发布 RC1** | [原版任务面板](docs/validation/CODEX_TASKS_20261227.md)支持[起草文稿、续改与切换版本](docs/validation/CODEX_REVISIONS_20261227.md)、[按项写作和保留部分稿](docs/validation/CODEX_WRITING_STEPS_20261227.md)、[空回车预览示例](docs/validation/CODEX_EXAMPLE_PREVIEW_20261227.md)、[小窗暂停](docs/validation/CODEX_COMPACT_PAUSE_20261227.md)、[中途暂停和补充要求](docs/validation/CODEX_WRITING_PAUSE_20261227.md)、[悬浮查看进度与停止](docs/validation/CODEX_TASK_COMPACT_20261227.md)、[在多份文稿间切换](docs/validation/CODEX_DRAFT_SWITCHING_20261227.md)、[在本机搜索窗口](docs/validation/CODEX_WINDOW_SEARCH_20261227.md)、[用一句话分步写作](docs/validation/CODEX_SPOKEN_STEPS_20261227.md)、[口令提交后自动显示进度小窗](docs/validation/CODEX_AUTO_COMPACT_20261227.md)、[单次口令显示进度小窗](docs/validation/CODEX_ONE_PHRASE_20261227.md)、[可在本机校对 PNG 文字](docs/validation/CODEX_IMAGE_TEXT_20261227.md)、[用快捷键打开、另存和保留文稿](docs/validation/CODEX_DRAFT_KEYS_20261227.md)、[给按钮步骤多留一秒预览](docs/validation/CODEX_BUTTON_PREVIEW_20261227.md)、[暂停后补一句自动继续](docs/validation/CODEX_SPOKEN_GUIDANCE_20261227.md)、[补充后回到原小窗位置](docs/validation/CODEX_GUIDANCE_RETURN_20261227.md)、[按文稿保留写作要求](docs/validation/CODEX_WRITING_STYLE_20261227.md)、[从选段新建文稿](docs/validation/CODEX_DRAFT_EXCERPT_20261227.md)、[核对停止动作所属的任务，计时扣除暂停等待](docs/validation/CODEX_STOP_AND_TIME_20261227.md)、[按当前任务与步骤核对面板按钮](docs/validation/CODEX_PANEL_ACTIONS_20261227.md)、[选段说一句并自动显示小窗](docs/validation/CODEX_EXCERPT_VOICE_20261227.md)、[本机对照选段并生成新版本](docs/validation/CODEX_EXCERPT_MERGE_20261227.md)、[找回收起的进度小窗](docs/validation/CODEX_RESTORE_PROGRESS_20261227.md)、[在面板启动一次口令](docs/validation/CODEX_PANEL_PHRASE_20261227.md)、[勾选几份正文汇总到本机新稿](docs/validation/CODEX_DRAFT_COLLECTION_20261227.md)、[点全文说一句后自动显示进度小窗](docs/validation/CODEX_FULL_PHRASE_20261227.md)、[小窗分步进度与暂停补充](docs/validation/CODEX_PROGRESS_STEPS_20261227.md)、[确认后显示进度小窗](docs/validation/CODEX_APPROVAL_PROGRESS_20261227.md)、[显示目标编号并拦截常见否定收尾](docs/validation/CODEX_REVIEW_AND_CUE_20261227.md)、[同一任务保留小窗位置](docs/validation/XYZLCU_2_0_0_RC1_20261227.md)、[唤起空白任务后等一句话](docs/validation/CODEX_TASK_SUMMON_20261227.md)、[查看原要求和复制整版](docs/validation/CODEX_TASK_EDITING_20261227.md)、[直接输入或拖入文字](docs/validation/CODEX_TEXT_ENTRY_20261227.md)、[预览和整理本机文件](docs/validation/CODEX_SOURCE_20261227.md)，也可规划练习和指定窗口的按钮步骤。[菜单栏](docs/validation/CODEX_ACTIVITY_20261227.md)提供任务摘要、未读结果和可选停止快捷键。单独标出一个按钮后，可用[“点它”](docs/validation/CODEX_FOLLOW_UP_20261227.md)在本机跟进一次。收到[休眠或会话切换通知](docs/validation/CODEX_WORKSPACE_20261227.md)会撤销待确认的操作、解除口令，并阻止外部按钮计划继续。独立应用需自己的辅助功能授权才能操作其他窗口。 |
| **快捷操作与 MCP · 2.0 RC1** | 面板支持最多六步的本机短句，逐步确认。MCP `locate` 可用 `buttons` 查看按钮，或用 `ax_only` 和 `point` 在指定窗口高亮。用新鲜的 `expect_match` 核对后执行一次 AXPress。校验点击要求完整标签。[验证记录](docs/validation/QUICK_ACTIONS_20261226.md) |
| **本机 Vision OCR** | 内置 Apple Vision 本机 OCR（`ocr`、`ocr --private`、`find --ocr`、`click --ocr`、`locate`），无需联网或云端依赖。定位时先查 AX，再回退 OCR。在 2.0 RC1 中，OCR 区域越界或裁剪失败时，识别前返回 `OCR_INVALID_REGION`。Vision 识别沿用命令剩余时间，超时后请求取消并丢弃迟到结果，不保证立即停止。成功时分别记录截图、预处理和识别耗时。[隔离探针](codex.md#ocr-20261226) · [窗口实测](docs/validation/QUICK_ACTIONS_20261226.md) |
| **浏览器 DOM 桥** | 可选 `dom` 桥接，支持 Chrome/Electron（本机 CDP）与显式开启的 Safari JavaScript。 |
| **安全护栏与视觉反馈** | 截屏不可见悬浮层（`sharingType = .none`）、物理鼠标接管自动中止、双击 Esc 紧急停止、循环熔断、`guide` 只读模式、`session-scope` 白名单与剪贴板保护、`screenshot --private` 隐私截屏，以及六阶段延迟统计。 |
| **统一移动端控制** | `xyzlcu mobile` 统一封装 iOS Simulator（`simctl`）与 Android（`adb`），可与 `batch` 组合调用。 |
| **XYZLCU.app** | 菜单栏控制中心与全新就绪检查窗口：一键辅助功能/屏幕录制引导、访达定位、1.5 秒自动权限轮询、屏幕录制后一键重启、紧急停止行内恢复，以及一键注册 Codex MCP（自动备份配置并支持复制 JSON）。 |
| **12 国语言本地化** | 完整原生支持 `en`、`zh-Hans`、`zh-Hant`、`ja`、`ko`、`de`、`fr`、`es`、`pt-BR`、`it`、`ru`、`ar`（完整 RTL），菜单栏随时即时切换，无需重启。 |
| **实时流与校验点击** | 常驻内存帧流（`xyzlcu stream`、MCP `live_latest_frame`）、AX 校验点击（`checked-click` / `checked_click`），以及对接 OpenAI Realtime 与 Gemini Live 的 `xyzlcu live`。见 [Live Mode](docs/LIVE_MODE.md)。 |
| **MCP 深度集成** | `xyzlcu-core mcp` 通过 stdio 暴露含 `run_plan`、`locate`、`locate_click`、`drag`、`stroke`、实时流与 `checked_click` 的工具，兼容 3 个协议版本；可选 `lane` 隔离并发代理。`xyzlcu doctor --mcp` 四层检测核心程序、握手、`focus_status` 与客户端注册状态。 |
| **版本监控与一键升级** | `XYZLCU.app` 后台自动监控 GitHub Releases（启动后 15 秒与每 6 小时检查，可关闭），支持在菜单栏、就绪检查窗口及 CLI（`xyzlcu update` / `xyzlcu upgrade`）一键升级，安装前强制校验 SHA-256 与 Developer ID（`9GZYHL8TWB`）签名。 |

`v1.1.0` 已包含：`hyper` 速度档、常驻实时帧流、AX 校验点击、`xyzlcu live`，以及选择器后台点击、专注会话 + `--unminimize-restore`、`--assert-no-contention` 误报与 `ocr --private` 末行精度修复。详见[更新日志](CHANGELOG.md)与 [Live Mode](docs/LIVE_MODE.md)。

## 快速开始

### 1. 安装或升级（正式版 `v1.1.7`）

从 [GitHub Releases](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.7) 下载 `xyzlcu-v1.1.7-macos-universal.zip` 和 `SHA256SUMS`：

```sh
shasum -a 256 -c SHA256SUMS
unzip xyzlcu-v1.1.7-macos-universal.zip
cd xyzlcu-v1.1.7-macos-universal
./install.sh
xyzlcu --version && xyzlcu --client-version
```

发布 ZIP 是完整安装包：包含 `xyzlcu`、`xyzlcu-core` 和完整的通用版菜单栏应用 `XYZLCU.app`（Developer ID Application 正式签名，Team 9GZYHL8TWB），以及 `install.sh`。运行 `./install.sh` 会同时安装 `~/.local/bin/xyzlcu` + `xyzlcu-core` 与 `/Applications/XYZLCU.app`，移除旧的 `/Applications/XYZLCU Agent.app` 并启动菜单栏应用，目标 Mac 无需 Swift/Xcode 编译。

两条命令均应输出 `1.1.7`。如需随时回滚到上一个已安装版本，可执行 `./build.sh --rollback` 或 `python3 scripts/install_pair.py --rollback`。

### 2. 从源码编译安装

以下安装步骤面向稳定版标签 `v1.1.7`。整合版任务面板见[RC2 入门](docs/AGENT_QUICKSTART.zh-CN.md#在-xyzlcu-中使用-codex)。

```sh
./build.sh --install
xyzlcu --version
```

### 3. 安装 `/Applications/XYZLCU.app`（稳定本地签名）

使用 `XYZLCU_AGENT_STABLE=1` 可让辅助功能与屏幕录制授权在重新编译后持续保留：

```sh
AGENT_STAGE="$(mktemp -d /tmp/xyzlcu-agent-XXXXXX)" && rm -rf "$AGENT_STAGE"
(cd Integrations/AgentControlCenter && XYZLCU_AGENT_STABLE=1 ./build.sh "$AGENT_STAGE")
rm -rf "/Applications/XYZLCU.app"
ditto "$AGENT_STAGE/XYZLCU.app" "/Applications/XYZLCU.app"
rm -rf "/Applications/XYZLCU Agent.app"  # remove the legacy bundle name, if present
rm -rf "$AGENT_STAGE"
open "/Applications/XYZLCU.app"
```

### 4. 连接 MCP 并验证就绪状态

```sh
# 注册到 Codex CLI（或直接在 XYZLCU 就绪检查窗口点击「一键注册」）
codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp

# 或打印适用于 Claude Desktop / Cursor 等客户端的 JSON 配置
xyzlcu mcp-config

# 运行完整四层 MCP 健康诊断
xyzlcu doctor --mcp
```

## 文档导航

| 文档 | 说明 |
| --- | --- |
| [智能体入门指南](docs/AGENT_QUICKSTART.zh-CN.md) ([English](docs/AGENT_QUICKSTART.md)) | 连接 Codex、Claude 或 Cursor 并完成第一次后台文档编辑。 |
| [用户手册](docs/USER_GUIDE.zh-CN.md) ([English](docs/USER_GUIDE.md)) | 专注模式、窗口锁、权限配置与常见问题排查。 |
| [XYZLCU 控制中心](Integrations/AgentControlCenter/README.md) | 菜单栏功能、就绪检查界面、稳定本地签名与 12 国语言说明。 |
| [MCP Doctor 诊断说明](docs/validation/MCP_DOCTOR.md) | `xyzlcu doctor --mcp` 四层检测项与客户端注册判定规则。 |
| [Live Mode](docs/LIVE_MODE.md) | `hyper` 速度档、常驻帧流、AX 校验点击与 `xyzlcu live`。 |
| [更新日志](CHANGELOG.md) | 包含 `v1.1.7`、`v1.1.6`、`v1.1.5`、`v1.1.4`、`v1.1.3`、`v1.1.1`、`v1.1.0`、`v1.0.1` 与 `v1.0.0` 的完整版本记录。 |
| [安全说明](SECURITY.md) · [参与贡献](CONTRIBUTING.md) | 安全模型、权限边界与贡献指南。 |

## `v1.1.7` 更新亮点

- **旧版本与残留清理**：`xyzlcu cache status` 与 `xyzlcu cache clean [--dry-run]` 现在也会处理旧的 XYZLCU 残留：`~/.local/bin` 里的 `macctl` 别名和带版本号的 `xyzlcu-<版本>` / `xyzlcu-core-<版本>`，`~/.local/lib/xyzlcu` 下的旧版本（清空后删除空目录），`~/.local/bin/.xyzlcu-install` 里的 `saved-*` 备份及其他过期条目，旧的 `/Applications/XYZLCU Agent.app`，`/tmp` 下非套接字的 `xyzlcu-*` 临时文件，以及 `~/.xyzlcu` 里遗留的旧截图、HTML/文本导出和 QA 二进制。加 `--no-legacy` 可只清理缓存。输出新增 `legacyFiles`、`legacyBytes`、`legacyPaths`、`removedLegacy` 和 `legacyFreedBytes`。
- **始终保留**：`~/.local/bin/xyzlcu`、`~/.local/bin/xyzlcu-core`、`.xyzlcu-install/active`、回滚槽 `previous`（以及它们引用的内容）、安装过程中的 `.stage-*` 目录、`/Applications/XYZLCU.app`、套接字与锁文件，以及 `agent-control.json`、sessions、transactions 等运行状态。
- **菜单与升级**：菜单栏「清理缓存」会显示并清理缓存和旧残留；`install.sh`（`xyzlcu upgrade` 也会调用）在安装后执行同样的清理，让之后的升级保持干净。安装时设置 `XYZLCU_SKIP_LEGACY_CLEANUP=1` 可跳过。

## `v1.1.7` 更新亮点

- **缓存清理**：新增 `xyzlcu cache`（或 `xyzlcu cache status`）查看 `~/.xyzlcu` 下可清理的缓存：旧截图目录 `store_shots`、`shots`、`captures`，临时目录 `tmp`/`cache`，轮转的 `latency.jsonl.*` 备份，以及过大的 `latency.jsonl` 多余部分。`xyzlcu cache clean [--dry-run]` 会清理这些缓存，并把 `latency.jsonl` 裁剪为最新 1,000 条。`agent-control.json`、套接字、锁文件和更新状态等运行状态与配置不会被删除。
- **延迟日志自动轮转**：`latency.jsonl` 超过 512 KB 时会原子地只保留最新 1,000 条，不再无限增长。
- **降低菜单栏空闲 CPU**：延迟摘要按日志的修改时间和大小缓存，变化时只读取最后 64 KB；空闲时守护进程探测由每 5 秒一次改为每 10 秒一次，打开菜单时仍会立即探测。
- **菜单中的清理缓存**：「守护进程与更新」二级菜单新增「清理缓存」，显示可清理大小，清理后显示释放的空间，12 种语言均已本地化。
- README 中把发布包内 `XYZLCU.app` 描述为 ad-hoc 签名的旧说明，已更正为使用官方 Developer ID 签名。

## `v1.1.5` 更新亮点

- **更紧凑的菜单栏下拉菜单**：`XYZLCU.app` 菜单改为更短、更原生的 macOS 布局（整体缩短约 40%），功能一个不少。
- **顶部状态栏**：32×32 pt 应用图标，粗体 `XYZLCU` 标题旁显示 `v1.1.5` 版本胶囊，副标题对比度更高；原来上下叠放的两个徽标合并为一个统一状态胶囊（如 `● 运行中 · 开放`）。
- **指标卡片**：「安全与范围」下的 4 行状态文字合并为一张圆角半透明卡片：第一行显示模式、应用范围与剪贴板状态，第二行显示派发状态和等宽数字的 p50/p95 延迟。
- **速度档位**：分区标题与当前档位说明放在分段控件上方的同一行。
- **快捷控制**：「人工接管」（暂停、停止或接管时变为「恢复派发」）与「紧急停止」（已停止或循环熔断时变为「重置接管 / 循环熔断」）并排组成双按钮栏。
- **二级菜单**：「Guide 只读模式」和「允许剪贴板读写」保留在一级菜单，其余控制项收进「控制与策略」「守护进程与更新」「语言」二级菜单，12 种语言（含阿拉伯语 RTL）均已本地化。
- **菜单栏 Logo 渲染**：矢量状态栏 Logo 改为栅格化为 1x 与 2x 位图，确保在菜单栏中稳定显示。

## `v1.1.4` 更新亮点

- **菜单栏 Logo**：原纯文字 `XYZLCU` 状态栏标题改为清晰的矢量模板 Logo（带指针箭头的 macOS 窗口），自动适配浅色与深色菜单栏；紧急停止时显示小方块角标，有可用更新时显示圆点角标。
- **菜单内显示 Logo 与版本号**：下拉菜单顶部在标题旁显示 `XYZLCU` 应用图标和 `v1.1.4` 版本胶囊，12 种语言（含阿拉伯语 RTL）均保持整齐。

## `v1.1.3` 更新亮点

- **原生 macOS 应用图标**：`XYZLCU.app` 现在内置银白金属风格应用图标 `AppIcon.icns`（`CFBundleIconFile`），在访达、程序坞和系统设置中显示。
- **Developer ID 正式签名**：发布包中的 `xyzlcu`、`xyzlcu-core` 与 `XYZLCU.app` 均使用 `Developer ID Application: Dalian Xinyuzhi Software Development Co., Ltd. (9GZYHL8TWB)` 正式签名并启用加固运行时（附安全时间戳），在任何一台 Mac 上升级后，辅助功能与屏幕录制授权都能保持有效。`build.sh`、`Integrations/AgentControlCenter/build.sh` 与 `scripts/package_release.sh` 会自动选用有效的 Developer ID Application 证书（可用 `XYZLCU_SIGN_IDENTITY` / `XYZLCU_AGENT_SIGN_IDENTITY` 指定），没有该证书的贡献者会回退到本地/ad-hoc 签名；`XYZLCU_AGENT_ADHOC=1` 仍可强制 ad-hoc。
- 就绪检查界面的「签名身份」一行与 `xyzlcu doctor --mcp` 会把 Developer ID 签名识别为稳定签名。
- `scripts/verify_release_archive.py` 同时支持并记录 Developer ID 签名（`signature: "developer-id"`、签发机构、Team ID）与贡献者的 ad-hoc 包，并校验 `XYZLCU.app/Contents/Resources/AppIcon.icns`。

## `v1.1.1` 更新亮点

- **完整发布包**：每个 GitHub Release ZIP（`xyzlcu-vX.Y.Z-macos-universal.zip`）现在都同时包含完整的通用版菜单栏应用 `XYZLCU.app`（12 国语言，使用官方 Developer ID 签名）、`xyzlcu`、`xyzlcu-core`，以及新增的 `install.sh`，一条命令即可安装命令行与 `/Applications/XYZLCU.app`，目标 Mac 无需编译。
- 菜单栏应用包名为 `XYZLCU.app`（原 `XYZLCU Agent.app`），Bundle ID `com.xyztech.xyzlcu.agent.control` 保持不变。
- `scripts/package_release.sh` 负责构建完整发布包，`scripts/verify_release_archive.py` 现在会强制校验包内的 `XYZLCU.app` 与 `install.sh`。

## `v1.1.0` 更新亮点

- **第 5 档速度 `hyper`（超瞬）**：位于 `instant` 之上，默认等待归零、输入合并、跳过叠加动画阻塞，菜单栏 12 国语言同步支持；Guide 模式、`focus` 锁、`--lane` 与后台零抢焦点隔离全部保留。
- **常驻实时帧流**：`xyzlcu stream start|stop|status|frame` 与 MCP `live_stream_*` / `live_latest_frame`，基于 ScreenCaptureKit 持续采集到内存环形缓冲。
- **AX 校验点击**：`checked-click`、`click --verify-target` 与 MCP `checked_click`，自动校验并吸附漂移坐标，超出 `--max-drift-pt` 则拒绝。
- **实时桥接**：`xyzlcu live` 对接 OpenAI Realtime 与 Gemini Live，密钥仅从环境变量读取。见 [Live Mode](docs/LIVE_MODE.md)。
- **对标 Skydive 的操控能力（PR #6）**：本地 `plan` / MCP `run_plan`、多 Agent `--lane` 隔离、`locate` / `locate-click`、后台 `drag` / `stroke --points`；并修复后台选择器点击、最小化 `focus` + `--unminimize-restore`、`--assert-no-contention` 误报与 `ocr --private` 精度。
- **MCP 工具增至 44 个**，并修复全部 12 份 README 的 HTML 语言切换栏。
