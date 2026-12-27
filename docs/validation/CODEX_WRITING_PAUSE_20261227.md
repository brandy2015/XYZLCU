# 1.2.0-dev.10 中途暂停与补充要求

2026-12-27 在 `main 61df530` 工作区验证。独立应用位于 `build/CodexTasks-dev.10/XYZLCU Quick.app`。[中文入门](../AGENT_QUICKSTART.zh-CN.md) · [原始结果和构建摘要](CODEX_WRITING_PAUSE_20261227.json) · [GitHub 与官方资料](../CODEX_REUSE.zh-CN.md)

## 在这台 Mac 上跑通了什么

用系统 LaunchServices 打开打包后的应用，在自己的输入框插入一条带收尾口令的模拟文字。要求 Codex 给虚构的评审写两项材料，第一项带“青松”。收起面板，看到菜单从规划变成 1/2，通过真实的菜单动作请求暂停。第一项写完后停在 1/2，观察 1.2 秒，停止入口仍可用。点击菜单摘要，补充“第二项的正文中必须写出代号‘海棠’”，点击继续，收起后看到 2/2。第一项的 UTF-8 字节和暂停前一致。只有后半部分出现新代号。最终只有一版，另存文件读回一致，重复写入同一路径被拒绝。

这是本机已登录 Codex 的一次真实规划和两次正文生成。AppKit 输入、菜单和按钮由测试程序操作。没有录音、读取通用剪贴板、用户文档或第三方窗口。该版本单独启动的辅助功能和屏幕录制状态均为 false。没有改变授权或控制模式。

<img src="../assets/codex-adjust-tasks-zh-hans.png" alt="自建三项计划示例，第二项正在写，底部可暂停或停止" width="588" />

<img src="../assets/codex-adjust-paused-zh-hans.png" alt="自建示例在第一项完成后暂停，底部可为剩余两项添加指示" width="588" />

## 操作边界

- 勾选分步完成后，规划中可选择先看计划，第一项开始前会暂停。在非末项时可让当前项写完再暂停。也可以提前点继续，要求仍从下一项生效。最后一项只提供停止。暂停不适用于其他应用的动作。
- [面板](../../Integrations/AgentControlCenter/QuickActionController.swift)将当前请求与补充输入分开。[菜单](../../Integrations/AgentControlCenter/ControlCenter.swift)核对每步的标识，只显示阶段和计数。收起、重新打开和收到工作区通知都不会自动继续。暂停等待期间没有挂起的规划进程或轮询定时器。进度保留在应用内存中，退出应用后无法恢复。
- [请求构建](../../Sources/IdentityProof/QuickCodexDraft.swift)把一行补充文字放在单独字段，按 UTF-8 最多 2048 字节。下一项开始时使用已提交的最新内容。再次暂停可以替换或清空它。全部提示按转义后 32 KiB 限制。若去掉补充就能通过大小检查，应用会停在本机等用户缩短。不会自动删减原文或重发已完成项。
- 继续之后，补充文字可随原始目标、所选文本和之前完成的内容发给 Codex，最多四次模型请求，包括一次规划。停止会保留已有的完整项，不会撤销已经发送的请求。模型能否理解每一条补充要求需要用户核对。

## 其他实测

| 入口 | 实际结果 |
| --- | --- |
| Swift 6.4.4，SDK 27.3，arm64 macOS 27.3 | 525 项通过。补充要求覆盖空白、换行、控制字符、字节边界、JSON 转义、旧版本隔离 |
| 离线控制器 | 43 个流程、80 次模拟请求通过。覆盖旧菜单、新任务、双击继续、早于本项完成的继续、替换或清空、暂停中停止、迟到返回、关闭和回收 |
| 超长补充 | 第一项 29,900 个 ASCII 字符，加 2048 个需转义的引号超过提示上限。未发送超限请求。缩短后发出的材料仍含完整首项 |
| 独立 AppKit 编辑框 | 2 个暂停流程、3 次模拟请求。未提交组字，退出选保留，收起后恢复输入，回车仅一次，第二项后 Esc 留下 2/3。另测原有中途停止和导出、6 个原文流程、系统选择框取消、20 秒跟进过期 |
| 菜单和窗口 | 12 种语言自检、不同宽度的暂停、继续及错误布局和系统启动通过。6 个退出测试通过。故意拖延的进程在 2512 ms 后仍未确认清理 |
| CLI 与 MCP | 126 项核心检查、68 项结构和传输检查、MCP doctor 通过。独立 Vision 短时限样本 2 ms，正常识别 3730 ms |
| 另一个已授权宿主与两个自建窗口 | 36 项全部通过。AX 读取跨越 20 秒确认期后拒绝派发。OCR 停止后 17 ms 返回，无迟到交付 |
| SCK 截图、准备、Vision 识别、CLI 共计 | 整窗 134、0、3485、3694 ms，区域 127、1、56、263 ms，均与按钮位置匹配。样本有冷热差异 |
| MCP 交替查询各 40 次 | 1.1.7 的 p50/p90 为 8.648/13.444 ms，dev.10 为 8.575/14.170 ms。单轮测量无法证明性能提升 |
| 本地包 | 解压后比对应用、核心和客户端、内置辅助程序，字节一致。arm64 与 x86_64 架构及本机 ad-hoc 签名验证通过。没有安装、公证、归档为正式发行版或发布 |

最低目标 macOS 13。未在 Intel 硬件、macOS 13 系统上运行。未测真实口述、物理键鼠、跨应用拖动、实际睡眠或用户切换。真实 Codex 验收仅覆盖这一条虚构要求，迟到、乱序和超限情况使用可控的模拟规划器。

## 复查

在此检查点的源码副本和新输出目录运行。图形部分需要 Mac 图形会话。离线测试不需要 Codex 账户。模拟应用只使用自己的临时窗口。

```sh
swift test
bash scripts/test-codex-flow.sh
bash scripts/test-codex-flow.sh --pause
bash scripts/test-codex-flow.sh --items
bash scripts/test-codex-flow.sh --entry
bash scripts/test-codex-flow.sh --picker
bash scripts/test-codex-flow.sh --expiry
bash scripts/test-codex-exit.sh
XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_quick_preview.sh
app="$PWD/build/CodexTasks-dev.10/XYZLCU Quick.app"
"$app/Contents/MacOS/XYZLCUAgent" --selftest
```

自有窗口样本要求已有授权。没有额外的 1.1.7 核心参数时不做成对性能比较。

```sh
XYZLCU_TEST_CODEX=0 python3 -B scripts/identity_integration_test.py "$app/Contents/Helpers/xyzlcu-core" --quick-actions
```

以下是单独的联网检查，使用已登录账户，最多四次请求。本次实测有五行 PASS，生成的文字和项目数量可能变化。

```sh
report=$(mktemp -d)
touch "$report/out" "$report/err"
open -n -g -W --stdout "$report/out" --stderr "$report/err" "$app" --args --selftest-codex-pause
cat "$report/out" "$report/err"
```
