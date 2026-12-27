# 1.2.0-dev.7 先标出一个按钮，再说“点它”

2026-12-27 本机开发记录，基线 `main 61df530`。独立应用位于 `build/CodexTasks-dev.7/XYZLCU Quick.app`。[逐项结果和包摘要](CODEX_FOLLOW_UP_20261227.json) · [图示与试用步骤](../AGENT_QUICKSTART.zh-CN.md) · [GitHub 复用说明](../CODEX_REUSE.zh-CN.md)

## 本机实测

| 路径 | 观察结果 |
| --- | --- |
| 打包应用，经系统启动，真实 Codex | 在练习区使用本机已登录的 Codex CLI 处理一次“「加一」按钮在哪里？请标出位置。”得到单步高亮，计数 0。合成 ⌘D 事件并把带收尾口令的文字交给原生输入框，收起面板，出现完成标记，读回 1。重复跟进被拒绝。没有录音或实际敲键。 |
| 真实 AX，模拟规划 | 测试宿主已有授权，目标为自建 AppKit 窗口。先标出一个按钮，跟进时使用本机解析，未向模拟规划器发第二次请求。重新确认前独立读数 5，确认后 6。再次跟进被拒绝。未操作第三方应用。 |
| 超时与停止 | 收起后实测读到倒计时 20、19、1。自首次观察约 19.997 秒时过期，未点击、无第二次请求。停止跟进后不会复用上次位置。另测过期期间保持管道打开，延迟读取从第 19665 到 20040 ms，核心拒绝点击。 |
| 预览界面 | 12 种语言，588 → 430 → 588 点的布局检查通过。离屏图片为本机 AppKit 示例。原生编辑器检查了 ⌘D、按键重复、输入法组合、收起与重开。单独经系统启动，辅助功能及屏幕录制均为 false。 |
| 离线回归 | Swift 513 项通过。30 个控制器场景、42 次模拟请求。选择面板取消 1 项，退出 6 项，故意延迟的规划器约 2.5 秒仍未确认清理，符合该用例的预期。CLI 等 126 项、身份与传输 68 项、MCP doctor 和独立 Vision 样本通过。 |
| 双窗口 | 36 项通过，0 跳过。整窗截图 147 ms、预处理 0 ms、识别 3600 ms。区域截图 130 ms、预处理 1 ms、识别 59 ms。关闭管道后 80 ms 返回，无 OCR 输出。开发版与 1.1.7 交替各 40 次，MCP 定位中位数 9.493 ms 和 11.058 ms。各项只代表当次样本。 |
| 构建 | macOS 27.3 arm64，SDK 27.3，Swift 6.4.4，最低 macOS 13。应用、CLI 和核心均有 arm64 与 x86_64。两个 ZIP 解包后通过字节比对和全架构 ad-hoc 签名检查。未做发布归档、公证或安装。未验证 Intel 实机、macOS 13 实机、真实休眠和用户切换。 |

## 约束与修复

1. [QuickCodexPlan](../../Sources/IdentityProof/QuickCodexPlan.swift) 仅对已经成功完成的单步标出操作保留一个短期引用。列表、多步、点击或文稿都不生成引用。只有完整短命令走本地跟进，其他表达仍按普通任务处理，可能发送给 Codex。
2. [QuickActionController](../../Integrations/AgentControlCenter/QuickActionController.swift) 使用包含休眠时间的 [ContinuousClock](https://developer.apple.com/documentation/swift/continuousclock)。在 20 秒内只能使用一次。到期、切换目标、启动新任务或收到相关工作区中断时，放弃旧引用。外部窗口重新查找时需要核对原窗口、标签的 UTF-8 字节、匹配和边界，再走现有计划确认与派发检查。派发后需独立核实业务结果，禁止自动重试。
3. [QuickActionView](../../Integrations/AgentControlCenter/QuickActionView.swift) 限定在当前 Codex 面板内切换口令。⌘D 不启动系统录音。首次测试对占位文字的断言失败，原生编辑器布局后普通占位值可为空而带格式的值仍在。改为检查实际显示值。窄窗中英文及日文提示曾截断，缩短提示、允许两行，复查各语言布局。
4. 未新增依赖、隐私授权、全局键盘监听或安装步骤。属于 macOS 菜单栏应用，不涉及 iOS 或 iPad 场景。发布所需隐私清单与签名仍需单独审计。

## 复查

在新目录的同版源码中执行。选择器测试只打开再取消临时选择面板。最后一条使用自建窗口，需要宿主已有授权。省略旧版核心路径时不做配对测量，少一项。默认规划使用模拟样本。

```bash
swift test
bash scripts/test-codex-flow.sh
bash scripts/test-codex-flow.sh --expiry
bash scripts/test-codex-flow.sh --picker
bash scripts/test-codex-exit.sh
XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_quick_preview.sh
app="$PWD/build/CodexTasks-dev.7/XYZLCU Quick.app"
"$app/Contents/MacOS/XYZLCUAgent" --selftest
XYZLCU_TEST_CODEX=0 python3 -B scripts/identity_integration_test.py "$app/Contents/Helpers/xyzlcu-core" --quick-actions
```

仅在想验证真实 Codex 时运行下面的独立检查。会用当前账户和网络处理一条内置练习请求。出现两行 PASS 表示本次标出及单次跟进符合预期。

```bash
report=$(mktemp -d)
touch "$report/out" "$report/err"
open -n -g -W --stdout "$report/out" --stderr "$report/err" "$app" --args --selftest-codex-follow
cat "$report/out" "$report/err"
```
