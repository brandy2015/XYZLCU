# 空白任务先在本机预览示例

本地开发版 `1.2.0-dev.19`，基线 `main 61df530`。见[模拟请求、独立场景和开发包摘要](CODEX_EXAMPLE_PREVIEW_20261227.json)。

<img src="../assets/codex-example-zh-hans.png" width="430" alt="写文稿时空回车只填示例，蓝色加号列表可执行同样操作" />

## 实际行为

普通 Codex 模式打开空白文稿或练习区。按回车或点加号列表按钮，只在本机填入示例并选中文字。此时会看到“示例尚未发送”。可以直接输入替换、用 ⌘Z 撤销、用 ⇧⌘Z 重做。确认后按一次回车或点箭头才发给 Codex。自己先输入任务时只需一次回车。

已有文稿或原文、外部目标、最近的按钮提示、正在组词、空白字符、显式分步选择或等待口令都不自动填示例。本地模式的空白练习仍显示操作预览，确认前不会改计数。已开启口令时继续适用[口令提交规则](CODEX_TASK_SUMMON_20261227.md)。

## 用同一套输入核对改动

内存中模拟规划，实际 AppKit 键盘窗口。仅送入自有编辑器的合成事件。没有实际向模型发送这批请求。

| 场景 | 变化前 | 变化后 |
| --- | ---: | ---: |
| 空文稿及练习区，各以回车或按钮首次提交 | 4 次请求 | 0 次请求 |
| 首次预览后，直接向窗口送入标记为连发的回车 | 4 次请求 | 0 次请求 |
| 保留或改写示例，另行明确提交 | 本项未对照 | 4 次明确操作，各一次请求 |

第一行对照上一个开发检查点。第二行对照本轮最初只做预填的中间实现。原先仅检查应用当前事件，在测试直接投递到窗口时可能读到不同的事件。[面板](../../Integrations/AgentControlCenter/QuickActionView.swift)改为检查本窗口正在处理的按键和鼠标事件。只拦截当前请求或补充要求的重复回车及小键盘 Enter、指定 Codex 按钮的后续连击。按事件类型分别使用 [Apple 的 isARepeat](https://developer.apple.com/documentation/appkit/nsevent/isarepeat) 和 [clickCount](https://developer.apple.com/documentation/appkit/nsevent/clickcount)。不监听其他窗口，不吞掉输入法组词。

[控制器](../../Integrations/AgentControlCenter/QuickActionController.swift)要求有效内置目标、活动编辑器、空白输入和可编辑状态，只对相应的手动操作填入示例。示例不会自动进入小窗或开启口令。关闭旧稿、处理原文、自动提交和外部授权仍使用各自原有路径。

## 验证和边界

- [8 个示例交互场景](../../scripts/fixtures/QuickEditingKeyChecks.swift)含双击、重复回车和小键盘 Enter、原样再提交、全选改写、组词、仅空格、撤销重做、收起恢复、已有资料、分步与口令、本地练习。共 4 次明确的模拟提交，没有真实 CLI 请求。
- 最早的离屏工具为练习区误用了 218 点高度。按应用实际的 276 点重新检查。首次新增布局自检直接引用私有视图，类型检查拒绝。改用计数控件的父视图，无需改变访问控制。12 种语言、430 和 588 点宽度的 96 张示例重测通过。
- 独立的已有权限宿主在自有临时窗口通过 43 项检查，0 跳过，0 失败。空外部输入没有示例或规划，计数仍为 4。预览本身 AX 和录屏为 false。
- 545 项 Swift 测试、16 组离线流程含 43 个通用场景、6 项退出检查通过。极慢退出样本保留未确认清理状态。CLI 126 项、传输 68 项、MCP 诊断与隔离 Vision 样本通过。SwiftPM 仍有既有警告。应用 Swift 6 严格类型检查、LaunchServices 启动、双架构验证和压缩包解包校验通过。
- macOS 27.3、Apple Silicon、Swift 6.4.4、SDK 27.3。最低部署目标 13。未在 Intel 或 macOS 13 运行。未测试物理按键、真实鼠标、听写、用户窗口或真实外部业务。上一次已登录 Codex 的真实写作证据保留在[独立检查点](CODEX_COMPACT_PAUSE_20261227.md)。未安装、提交、发布、公证、改权限或控制模式。

## 复查

在此检查点的源码副本和新输出目录运行。图形部分需要 Mac 图形会话。离线测试不需要 Codex 账户。模拟应用只使用自己的临时窗口。

```sh
swift test
bash scripts/test-codex-flow.sh --examples
bash scripts/test-codex-flow.sh --all
bash scripts/test-codex-exit.sh
XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_quick_preview.sh
app="$PWD/build/CodexTasks-dev.19/XYZLCU Quick.app"
"$app/Contents/MacOS/XYZLCUAgent" --selftest
```

自有窗口样本要求已有授权。没有额外的 1.1.7 核心参数时不做成对性能比较。

```sh
XYZLCU_TEST_CODEX=0 python3 -B scripts/identity_integration_test.py "$app/Contents/Helpers/xyzlcu-core" --quick-actions
```
