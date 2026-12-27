# 1.2.0-dev.9 一句话生成多项文稿

2026-12-27 本地开发验证，基线 `main 61df530`。应用位于 `build/CodexTasks-dev.9/XYZLCU Quick.app`。[试用说明](../AGENT_QUICKSTART.zh-CN.md) · [逐项结果与构建摘要](CODEX_WRITING_STEPS_20261227.json) · [GitHub 复用决定](../CODEX_REUSE.zh-CN.md)

## 本机实测

- 用 LaunchServices 打开打包版本，在真实 AppKit 输入框模拟一次带收尾口令的文本。任务要求给虚构的评审写两份材料。经本机已登录的 Codex 完成一次规划和两次起草。收起后，菜单从规划进入 1/2 和 2/2。写第二项时能看到第一项含指定代号，停止入口仍在。最终文稿完整保留第一项，第二项也包含指定代号。版本菜单只有一版。临时导出并读回字节完全一致，第二次写入同一路径被拒。
- 另一组测试经真实面板和可控的模拟规划器，规划三项。收起后到 2/3，返回面板，选择保留未保存内容，再停止。只保留第一项，迟到的第二项无法覆盖。没有请求第三项。临时导出与第一项一致。该停止场景不用网络。
- 独立应用以正常方式自检时，辅助功能与屏幕录制都未获授权。真实窗口测试另由有权限的宿主操作两个自建 AppKit 样本。未处理第三方窗口、用户文稿或通用剪贴板，没有变更权限、控制模式、安装或发布。

## 功能范围

[WritingRun](../../Sources/IdentityProof/QuickCodexDraft.swift) 使用原有的提纲和正文协议。勾选只对这次提交生效，默认关闭。规划返回 1–3 项，随后每项发一次请求。每次可能包含所选的整版文稿或原文、任务要求和完整的已完成部分。单次提示包括 JSON 转义和说明在内限 32 KiB，拼好的文稿限 48 KiB。超限会停下并保留前面已经通过检查的内容。每次模型调用分别计时。模型生成的标题、正文都作为文字处理。

[控制器](../../Integrations/AgentControlCenter/QuickActionController.swift)在界面线程外准备请求、解析响应和准备部分稿。在发布前再次核对任务身份和版本。中断时若已完成整项，历史中只增加一个带完成数量的版本。首项完成前停止保留原稿。选择现有版本再提交会开启新任务。退出前请主动另存。停止限制后续请求，已发出的网络请求可能已经被处理或消耗额度。

<img src="../assets/codex-steps-tasks-zh-hans.png" alt="三项计划的离屏示例，已写完第一项" width="588" />

<img src="../assets/codex-steps-partial-zh-hans.png" alt="中途停止后保留第一项，版本标题标出 1/3" width="588" />

## 回归结果

| 环境 | 结果 |
| --- | --- |
| Mac arm64，macOS 27.3，SDK 27.3，Swift 6.4.4 | Swift 522 项通过。目标 macOS 13，应用、客户端和核心均含 arm64 与 x86_64。解压后逐个验架构、签名及二进制内容 |
| 离线检查 | 126 项核心检查、68 项结构与传输检查及 MCP doctor 通过。独立 Vision 测试短时限 1 ms，正常识别 3745 ms |
| 模拟规划器 | 36 个流程、62 次模拟请求通过。覆盖选项重置、迟到计划、第三项超时、首项拒绝、超长提示和保留原稿。另有 6 项输入场景、原生文件选择框取消、实际 20 秒过期测试 |
| 应用 | 12 种语言自检、真实预览启动与面板操作通过。6 个退出场景通过。故意拖延的子进程达到 2506 ms 后退出等待结束，清理仍未确认 |
| 两个自建窗口 | 36 项通过，无跳过。确认到期、后台 AX、OCR 停止及整窗与区域识别分开验证。断开管道后 26 ms 返回且未交付 OCR 结果 |
| SCK 截图、准备、Vision 识别、CLI 总时长 | 整窗 128、0、3237、3447 ms。区域 130、1、52、269 ms。两种路径都匹配独立定位的按钮。样本有冷热差异 |
| MCP 交替查询，每版 40 次 | 1.1.7 的 p50/p90 为 11.516/16.711 ms，dev.9 为 9.614/15.359 ms。只描述本次样本 |

首轮字节上限测试误把恰好 48 KiB 作为超限，已修正为边界允许、多一字节拒绝。实机样例在口令前加分隔符，按现有规则核对去掉分隔符后的请求。未使用真实麦克风、物理键鼠、跨应用拖放、实际休眠或用户切换。未在 Intel 硬件及 macOS 13 上实跑。开发包为本地 ad-hoc 签名，未公证或公开发行。

## 在本次源码副本中复查

使用全新输出目录。在这台 Mac 上运行 AppKit 部分需图形会话。下面的模拟任务不需要已登录的 Codex。

```sh
swift test
bash scripts/test-codex-flow.sh
bash scripts/test-codex-flow.sh --items
bash scripts/test-codex-flow.sh --entry
bash scripts/test-codex-flow.sh --picker
bash scripts/test-codex-flow.sh --expiry
bash scripts/test-codex-exit.sh
XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_quick_preview.sh
app="$PWD/build/CodexTasks-dev.9/XYZLCU Quick.app"
"$app/Contents/MacOS/XYZLCUAgent" --selftest
```

已授权的样本宿主可执行下面的自有窗口回归。没有单独的 1.1.7 基线时不含成对耗时比较。

```sh
XYZLCU_TEST_CODEX=0 python3 -B scripts/identity_integration_test.py "$app/Contents/Helpers/xyzlcu-core" --quick-actions
```

下面的独立验收会启动另一个测试实例，经网络使用当前账户的 Codex 额度，最多四次请求。模型生成内容与项目数可能变化。本次观察到三行 PASS。

```sh
report=$(mktemp -d)
touch "$report/out" "$report/err"
open -n -g -W --stdout "$report/out" --stderr "$report/err" "$app" --args --selftest-codex-items
cat "$report/out" "$report/err"
```
