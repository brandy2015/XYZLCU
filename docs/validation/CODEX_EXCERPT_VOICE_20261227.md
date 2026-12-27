# 选一段，说完就看进度

本机预览 `1.2.0-dev.30`，基线 `main 61df530`。[验证数据和构建摘要](CODEX_EXCERPT_VOICE_20261227.json) · [固定练习文字](../assets/codex-passage-sample.txt) · [参考项目](../CODEX_REUSE.zh-CN.md)

在「写文稿」里打开练习文字，选中第二段，点 **选段说一句** 或让正文保持焦点按 **⇧⌘D**。核对新稿里只剩要发出的内容，用系统听写或打字输入「改成一句提醒，保留组名和日期，开始执行」。在两秒倒计时内按 Esc 可以取消。手动回车会立即提交并留在原面板。小窗中的红色按钮可停止，点文字区能展开核对原稿和结果。

| 先选文字 | 查看新稿的发送范围 | 确认或取消 |
| --- | --- | --- |
| <img width="270" src="../assets/codex-ask-selection-zh-hans.png" alt="正文选中后同时出现选段新建与选段说一句"> | <img width="270" src="../assets/codex-ask-armed-zh-hans.png" alt="独立新稿，提示只发选段和要求"> | <img width="270" src="../assets/codex-ask-pending-zh-hans.png" alt="两秒倒计时，可按 Esc 取消"> |

深色宽面板示例 · [选择段落](../assets/codex-ask-selection-en.png) · [发送前](../assets/codex-ask-pending-en.png)。图为固定文字的离屏 AppKit 渲染，不含真实用户内容。

## What goes to Codex

Select the middle paragraph in the Quick preview. Press **⇧⌘D** or use the waveform beside **Ask about selection**. Check that the new document contains only that passage. With English selected, type or dictate “Make this a short reminder, run it now”. Esc cancels during the two-second countdown. Return submits in the full panel. The one-shot cue opens floating progress. The old document, its request and its writing preferences stay separate.

## 发送范围与停止

- 只有明确新建选段后，提交才只包含这份选段副本和本次要求。单纯选中文字、按普通 ⌘D 或在原稿直接提交仍按原有全文处理。**⇧⌘N** 只在本地建立副本。提取不访问系统剪贴板。
- [控制器](../../Integrations/AgentControlCenter/QuickActionController.swift)沿用[选区校验](CODEX_DRAFT_EXCERPT_20261227.md)。每次绑定新文稿、任务标识、初始版本、可见内容与发送提示。失焦、切稿、90 秒超时或 Esc 取消等待。输入法组字中不提交。修改要求会重新计时。临时关闭自动小窗后仍可在大面板提交。
- 默认为一次改写请求。口令不允许绕过分步选项。停止后丢弃迟到回复，不保证远端已终止或不产生用量。文稿驻留在内存，退出前请另存。没有自动启动听写、录音或新增系统级快捷键。

## 验证记录

- 通过 LaunchServices 启动打包的 Quick，调用已登录 Codex 处理三段合成文字中的中段，一次真实改写、7 项检查通过。观察到 2 和 1 两档提示、小窗和停止入口，结果含「青松」和「周五」，没有另两段的名称或未发要求。临时导出逐字节相同，重新切换后原文、未发要求和新结果都在。输入由测试程序写入自有编辑框。
- [选段口令夹具](../../scripts/fixtures/QuickDraftWorkspaceChecks.swift)有 11 个场景、3 次模拟请求。核对请求载荷、取消、停止、迟到结果、组字、旧按钮、改稿、改提示、失焦和容量。第一次隔离编写夹具时误把结果结尾的格式换行当成额外内容，按现有解析契约更正预期，保留字节核对。
- 独立 Quick 启动和真实改写各出现一次系统输入服务 `TSMSendMessageToUIServer` 消息发送失败。另以临时偏好对 dev.29 和 dev.30 各启动 4 次，8 次启动验证均通过，两版各出现同一条诊断一次。没有确定该消息的成因，也没有据此验证系统听写。
- 首次全套测试在 `--return-progress` 前 4 个场景通过后，移动面板场景 5 秒内未等到模拟规划请求。没有足够信息定位是哪次请求。仅在夹具中增加失败时的阶段、请求数、焦点和编辑状态，不记录输入内容，不放宽等待条件。重跑完整 29 组通过。另以独立临时环境再跑两轮，均通过 8 个场景、22 次模拟请求，包含移动面板后仍只提交一次、停在大面板并能停止。未能确认首轮超时原因。
- 575 项 Swift、菜单归属与 6 项退出、12 种语言自检，以及深浅配色、430 和 588 点宽、四种状态合计 192 张离屏渲染通过。命令行 126 项、结构化身份与传输 68 项、MCP doctor、Vision 截图与识别样本通过。
- 本版独立 Quick 的 AX、录屏均为 false。已授权的独立测试宿主配合模拟规划器，双窗口 50 项全部通过。真实 Codex 配合外部自有窗口的测试见[上个检查点](CODEX_PANEL_ACTIONS_20261227.md)。
- arm64、macOS 27.3、SDK 27.3、Swift 6.4.4，最低目标 macOS 13。应用、核心和客户端均核对双架构、临时签名和解包一致性。未安装、公证、发布、提交或变更权限和控制模式。未验证真人听写、实体按键、系统全局热键、用户窗口、Intel 或 macOS 13 真机。

## 复现

```sh
swift test
bash scripts/test-codex-flow.sh --excerpt-voice
bash scripts/test-codex-flow.sh --return-progress
bash scripts/test-codex-flow.sh --all
bash scripts/test-codex-exit.sh
```

下列独立自检会使用已登录的 Codex 处理一段固定样本，可能产生用量。检查 7 项 PASS 和独立的标准错误。

```sh
app="build/CodexTasks-dev.30/XYZLCU Quick.app"
report="$(mktemp -d)"
touch "$report/out" "$report/err"
open -n -g -W --stdout "$report/out" --stderr "$report/err" "$app" --args --selftest-codex-excerpt-voice
cat "$report/out" "$report/err"
```
