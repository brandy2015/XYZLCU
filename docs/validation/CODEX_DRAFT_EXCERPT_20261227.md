# 从选段开始一项独立任务

本机预览 `1.2.0-dev.27`，基线 `main 61df530`。[实测数据和构建摘要](CODEX_DRAFT_EXCERPT_20261227.json) · [开源参考及选型](../CODEX_REUSE.zh-CN.md)

## 怎么用

1. 保存并退出旧版 Quick，打开 `build/CodexTasks-dev.27/XYZLCU Quick.app`。选择“写文稿”，打开或输入一份有几段文字的原文，也可使用已经生成的正文。
2. 在正文区选中一段连续文字。点**选段新建**，或在正文有键盘焦点时按 **⇧⌘N**。只划选时，**提交、另存为、复制整版仍然使用原来的全文**。
3. 核对左上角的文稿编号已变化，新稿只包含要处理的文字。按 **⌘D** 后，用已开启的系统听写或键入“把原文写成一句简短提醒，开始执行”。也可直接输入要求，按回车。提交会把新稿和这次要求交给 Codex，可能消耗用量。
4. 点小窗按钮查看后台进度，点停止可结束后续处理。用左上角文稿菜单切回原稿，原有正文、未发送的要求和图钉设置保留。新稿初始未保存，退出前请另存需要的内容。

<img src="../assets/codex-excerpt-selection-zh-hans.png" width="430" alt="原稿选中中间一段，正文上方出现选段新建按钮，发送范围仍是当前全文。" />

<img src="../assets/codex-excerpt-draft-zh-hans.png" width="430" alt="新的二号文稿只包含刚才所选文字，另有单独的任务输入框。" />

以上是自有控件的离屏示例。另有[英文选段](../assets/codex-excerpt-selection-en.png)和[英文新稿](../assets/codex-excerpt-draft-en.png)。

## 取用范围

[正文视图](../../Integrations/AgentControlCenter/QuickActionTaskView.swift)只在空闲文稿中给出单一连续范围。界面在执行中、等待口令或工作表打开时不提供此操作。[控制器](../../Integrations/AgentControlCenter/QuickActionController.swift)核对正文、文稿版本和范围，离开输入框后再次核对。[工作区](../../Sources/IdentityProof/QuickCodexDraft.swift)拒绝无效 UTF-16 位置、半个组合字符、仅空白、超出 24 KiB 的文字和超出 5 份文稿的操作。不截断也不扩大选区。保留所选空格、换行和原始 Unicode 编码。这个入口不会读写通用剪贴板、取其他应用的选区、覆盖原文件或发送模型请求。

## 验证

- **登录实测**。本机 Codex 一次固定改稿，5 条检查通过。在三段合成文字中选中间一段，点选段新建，使用波形按钮和自有编辑框中的合成口令提交，无需按回车。小窗和停止入口可见。结果保留“青松”和“周五”，不含“红枫”和“白桦”。与临时导出的正文逐字节一致。切回原稿，完整原文和待发任务仍在。模型输出只能说明结果，实际提示范围另由离线测试直接检查。
- **隔离验证**。[5 个数据测试](../../Tests/IdentityProofTests/QuickDraftExcerptTests.swift)覆盖组合字符和表情、CRLF、极端范围、字节上限和拒绝时保留旧文稿。[6 个 AppKit 场景](../../scripts/fixtures/QuickDraftWorkspaceChecks.swift)使用 1 次模拟请求。检查所选文字与新要求逐字节进入请求，周边内容、旧任务与图钉要求没有进入。验证选择变化、错误修饰键、重复按键、多段拒绝、同形异码、停止后的迟到回复、切回原稿及五份占满。
- **回归**。572 项 Swift，26 组离线界面，含 43 项基础流程、80 次模拟请求。6 项退出，命令行 126 项、结构化传输 68 项、MCP doctor 和 Vision 样本通过。已有授权宿主验证自有双窗口 49 项，无跳过。独立 Quick 的 AX 和录屏均为 false。12 种语言、两档宽度、两种配色和三种状态合计 144 个离屏样本。检查按钮尺寸、命中、遮挡及执行时隐藏。
- **环境**。本机 arm64 macOS 27.3、SDK 27.3、Swift 6.4.4。目标 macOS 13，应用、CLI、核心均有 arm64 和 x86_64，临时签名与 ZIP 解包核对通过。未验证实体按键、物理拖选、真人听写、系统另存面板人工确认、Intel 或 macOS 13 真机。未安装、公证、提交、发布或更改系统权限与控制模式。退出后可打开 dev.26 回退。

## 复现

```sh
swift test
bash scripts/test-codex-flow.sh --excerpt
bash scripts/test-codex-flow.sh --all
bash scripts/test-codex-exit.sh
```

以下命令通过本机登录的 Codex 提交一次固定样本，可能消耗用量。

```sh
app="build/CodexTasks-dev.27/XYZLCU Quick.app"
report="$(mktemp -d)"
touch "$report/out" "$report/err"
open -n -g -W --stdout "$report/out" --stderr "$report/err" "$app" --args --selftest-codex-excerpt
cat "$report/out" "$report/err"
```
