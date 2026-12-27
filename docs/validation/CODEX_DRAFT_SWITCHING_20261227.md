# 1.2.0-dev.14 保留文稿与新建任务

2026-12-27。仍为基线 `main 61df530` 上的本地开发预览。[实际数据及摘要](CODEX_DRAFT_SWITCHING_20261227.json)和[使用说明](../AGENT_QUICKSTART.zh-CN.md)。

## 变化与验证

在同一份一次性 AppKit 样本里放入一份未保存的原文，再触发「新任务」。原实现出现放弃提示。回答保留后仍显示原文，无法直接转到第二份。新实现立即打开空白任务。左上角的编号菜单保留返回入口，关闭当前文稿另有菜单项。

| 检查 | 原流程 | 本次流程 |
| --- | --- | --- |
| 放弃提示次数 | 1 | 0 |
| 当前面板中的版本数 | 1 | 0 |
| 可以放入另一份原文 | 否 | 是 |
| 仍持有工作 | 是 | 是 |

<img src="../assets/codex-switch-blank-zh-hans.png" width="588" alt="新任务的空白面板及左上角文稿入口" />

<img src="../assets/codex-switch-return-zh-hans.png" width="588" alt="切回原稿后查看选中版本和未发送的要求" />

示例图为 AppKit 离屏样本。真实检查使用独立的输入及回读断言。

## 打包版与真实 Codex

用 LaunchServices 启动此 Mac 上的独立预览，传入 `--selftest-codex-drafts`。本机已登录 Codex，模拟材料与按钮动作均在应用内产生。只为第二份虚构会议邀请请求一次改写。

1. 打开第一份本机文字和一条未提交的要求，点新任务，确认新输入框为空。
2. 在第二份预览中要求改成一句礼貌邀请，收进悬浮小窗。完成后菜单显示完成状态，第二份有两个版本，改写结果包含指定地点与日期用语。
3. 切回第一份，原文、未发送要求和版本选择仍相符，没有启动新任务。
4. 切回第二份，选中改写版，正文与先前结果按 UTF-8 字节相同。

四项通过。标准错误同时出现一次 `TSMSendMessageToUIServer` 发送失败（-1）。同一包再单独运行两次 `--selftest-preview` 和两次 `--selftest-entry`，四次通过，标准错误均为空。没有重放联网任务，未确定系统警告原因，未改输入源或系统服务。单凭模型返回内容无法证明请求范围。另用离线替身直接核对请求内容，并使前一条已停止的请求在切换后才回送。

## 版本与输入的保护

- [版本集合](../../Sources/IdentityProof/QuickCodexDraft.swift)只保存非当前文稿。至多 5 份含当前稿，每份不超过 20 版。原文上限 24 KiB，每个正文上限 48 KiB，待提交要求上限 2048 个 UTF-8 字节。包含输入的空白文稿也可占一份。上限针对保留的文字，未衡量总内存。不会淘汰旧版本或写入永久历史。
- [面板](../../Integrations/AgentControlCenter/QuickActionController.swift)按编号交换。按钮、菜单实例、任务状态、选中版本、可见正文与原有输入须匹配。运行、文件框、保存、输入法组词或输入超限时不交换。切换解除一次性口令和分步选项，不重复提交任何任务。关闭单份或退出前检查未保存内容。菜单不出现正文、文件名或要求。已另存的副本不会因关闭而被删除。
- [6 项数据层测试](../../Tests/IdentityProofTests/QuickDraftWorkspaceTests.swift)包括 5 × 20 版本、连续 100 次切换、同标题、不同 UTF-8 字节、原文与保存标记、部分稿、空白输入与超出容量。拒绝时检查原有选择和内容。
- [9 个 AppKit 场景](../../scripts/fixtures/QuickDraftWorkspaceChecks.swift)使用 5 次模拟请求。覆盖按钮命中、原生菜单实际弹出和取消、菜单动作、停用旧菜单、撤销和重做、正在组词、满额交换、单份关闭与取消、退出保护、离线模式收起、取消后迟到回执、部分稿 1/2 及恢复未发送要求。
- 12 种语言、430 和 588 两种宽度、空白和已有文稿及满额三个状态共 72 张离屏样本。原布局中窄窗出现 16 处控件宽度不足。按需要缩短本地模式为带辅助说明的图标后，同组样本未再测出越界。应用自检另核对中心命中、禁用、恢复完整标签和隐藏状态。

## 回归范围

- macOS 27.3，Apple Silicon，Swift 6.4.4。目标 macOS 13，CLI、核心和独立预览包含 arm64 和 x86_64。解包比对可执行文件、架构及 ad-hoc 签名通过。Swift 531 项、核心 126 项、传输 68 项、MCP doctor、43 个离线流程和 6 个退出场景通过。故意迟退的样本等待 2513 ms 后仍报清理未确认。样本自行结束。
- 独立预览读到 AX 与录屏均为 false。另用已有授权宿主和自有测试窗口运行 38 项，零跳过。整窗截图 141 ms、Vision 识别 3667 ms。区域截图 141 ms、准备 1 ms、识别 64 ms。关闭输入后 38 ms 结束测试查询，未返回 OCR 结果。独立离线样本中，截图错误、延迟截图、短识别期限及正常识别分别为 1、57、1、3462 ms。超时不证明底层识别已经退出。
- 未运行系统听写、物理按键和鼠标、通用剪贴板、真实第三方窗口业务操作、Intel 或 macOS 13 真机。未安装、注册新后台服务、改权限、公证或发布。

## 复查

在此检查点的源码副本和新输出目录运行。图形部分需要 Mac 图形会话。离线测试不需要 Codex 账户。模拟应用只使用自己的临时窗口。

```sh
swift test
bash scripts/test-codex-flow.sh
bash scripts/test-codex-flow.sh --summon
bash scripts/test-codex-flow.sh --drafts
bash scripts/test-codex-flow.sh --compact
bash scripts/test-codex-flow.sh --keys
bash scripts/test-codex-flow.sh --pause
bash scripts/test-codex-flow.sh --items
bash scripts/test-codex-flow.sh --entry
bash scripts/test-codex-flow.sh --picker
bash scripts/test-codex-flow.sh --expiry
bash scripts/test-codex-exit.sh
XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_quick_preview.sh
app="$PWD/build/CodexTasks-dev.14/XYZLCU Quick.app"
"$app/Contents/MacOS/XYZLCUAgent" --selftest
```

自有窗口样本要求已有授权。没有额外的 1.1.7 核心参数时不做成对性能比较。

```sh
XYZLCU_TEST_CODEX=0 python3 -B scripts/identity_integration_test.py "$app/Contents/Helpers/xyzlcu-core" --quick-actions
```

以下为独立联网检查。它会向本机已登录的 Codex 提交第二份虚构会议邀请和一条改写要求。请在适合联网时单独运行。本次实测为四行 PASS。结果可能随模型输出变化。

```sh
report=$(mktemp -d)
touch "$report/out" "$report/err"
open -n -g -W --stdout "$report/out" --stderr "$report/err" "$app" --args --selftest-codex-drafts
cat "$report/out" "$report/err"
```
