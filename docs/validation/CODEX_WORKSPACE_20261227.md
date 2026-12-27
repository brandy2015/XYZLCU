# 1.2.0-dev.6 睡眠、切换用户与计划到期

2026-12-27 本机开发记录。基线 `main 61df530`。应用 `build/CodexTasks-dev.6/XYZLCU Quick.app`。没有安装、发布、修改权限或控制模式。[逐项结果、构建和 ZIP 摘要](CODEX_WORKSPACE_20261227.json) · [上一版真实 Codex 文稿检查](CODEX_SOURCE_20261227.md)

## 使用效果

- 收到 Mac 即将睡眠、显示器休眠或用户会话切出通知时，解除待提交口令、撤销待确认的预览，停止外部窗口计划的后续步骤。未提交的文字保留。再操作时须重新核对。普通切换应用与 × 收起面板仍可保留后台任务。
- 已完成的步骤保留计数。派发中的点击可能已经生效，请自行核对业务结果。不会杀死目标或 AX 工作者，也不会重放计划。
- 后台文稿与练习继续按原有流程处理。计算时间包含系统睡眠，长时间睡眠可能令规划超时。停止前已经完成的文稿仍在内存。

## 问题与修复

Apple 将 [systemUptime](https://developer.apple.com/documentation/foundation/processinfo/systemuptime) 定义为开机后保持清醒的时间。原有 20 秒确认窗口依赖这个值，系统睡眠会延长用户看到的实际有效期。旧版核心只在面板管道关闭时收到停止信号，未在点击前独立检查面板确认的时限。

在隔离进程中投递 `NSWorkspaceWillSleepNotification` 后，修复前的本地预览仍允许确认。另以旧版独立核心、真实测试窗口和保持打开的管道做对照，附带新的时间字段，时间已过 21 秒。旧版没有该字段的处理逻辑，退出码 0，`clicked=true`，独立读回计数 2 → 3。此项只证明旧核心没有独立时间检查，未对真实设备执行睡眠。

- `QuickActionController.swift` 在 [NSWorkspace.notificationCenter](https://developer.apple.com/documentation/appkit/nsworkspace/notificationcenter) 上订阅 [willSleep](https://developer.apple.com/documentation/appkit/nsworkspace/willsleepnotification)、[screensDidSleep](https://developer.apple.com/documentation/appkit/nsworkspace/screensdidsleepnotification) 和 [sessionDidResignActive](https://developer.apple.com/documentation/appkit/nsworkspace/sessiondidresignactivenotification)。在主线程调用原有撤销或停止逻辑，释放控制器时移除观察者。AppKit 通知只能说明本进程收到了相应事件，不能当作所有锁屏方式的检测器。
- 口令提交和规划请求使用 [ContinuousClock](https://developer.apple.com/documentation/swift/continuousclock)，收尾口令到期时再次检查本次的 90 秒限制。计时包含睡眠。等待文件系统、系统 API 或目标返回仍有协作限制。
- 面板与核心需要比较同一个时点。复用仓库 `BoundedSocketIO.swift` 和 C 客户端采用的 Darwin `CLOCK_MONOTONIC`。已查本机 macOS 27.3 SDK 的 `usr/share/man/man3/clock_gettime.3`，此时钟在系统睡眠时继续计时。面板给其独立进程传入最早匹配时的起点。最后一次派发保护仍会核对管道、窗口、目标、控制状态及原有命令期限。时间戳只用于拒绝过期操作，不能证明身份或授予操作权限。
- 保持独立应用与嵌入核心配对。启用私有 `XYZLCU_QUICK_PIPE=1` 的面板点击在时间戳缺失、无效、来自未来或已经过 20 秒时会被拒绝。独立 CLI 和 MCP 的正常用法不需要传入这些环境变量。

## 结果

| 范围 | 本轮证据 |
| --- | --- |
| 回归 | 510 项 Swift 测试通过，含 12 项快捷操作策略检查。19.999 秒有效，20 秒拒绝。后获得的匹配不能延长整份计划期限。 |
| 跨进程 | 真实自建窗口从确认计时的第 19660 ms 开始延迟 AX 读取，在第 20035 ms 放行。管道全程打开。核心拒绝派发，退出码 6，`QUICK_ACTION_EXPIRED`，计数不变。另测缺失、非数字、未来和过期的起点。 |
| 真实面板与自有窗口 | 固定模拟规划输出，真实 AppKit 编辑器、AX 和计数器。模拟睡眠时取消含口令的文字，在 1 秒观察期内没有请求。模拟用户切换后，隐藏计划无法再确认。第二个计划确认三步后收起，计数 4 → 5 时模拟显示器休眠，阻止剩余两步。观察 2 秒且重新打开后保留 1/3。 |
| 离线流程 | 27 个场景、37 次模拟请求通过。包含旧确认撤销、重新请求、后台练习和文稿保留。首轮新增文稿样本误用了改稿格式，按提纲的两个章节编号修正模拟响应后通过。原生文件面板取消用例与 6 个退出用例通过。 |
| 核心与 OCR | 双窗口 35 项通过，0 跳过，另有 126 项本机检查、68 项身份和传输检查、MCP doctor 及独立 Vision 样本。整窗截图 147 ms、识别 4085 ms。区域截图 141 ms、识别 64 ms。关闭管道后 18 ms 返回且没有输出 OCR 结果。开发版与 1.1.7 交替各测 40 次，定位中位数分别为 13.200 ms 与 14.270 ms，不据此推断整体速度。 |
| 构建 | macOS 27.3 arm64，SDK 27.3，Swift 6.4.4，目标 macOS 13。应用和两种面板样本通过 Swift 6 警告视为错误的类型检查。应用、CLI、核心为 arm64 和 x86_64，两个 ZIP 解压后逐个比对、验证本地 ad-hoc 签名。 |
| 使用限制 | 12 种语言及系统启动自检通过。单独运行预览的辅助功能和屏幕录制仍是 false。操作自建窗口的测试宿主已有授权。没有实际睡眠、切换用户、录音、操作第三方应用或更改用户权限。没有在本版再次调用真实 Codex，未测试 Intel 实机、macOS 13 实机或发布公证。 |

这是 macOS 原生菜单应用，未新增 iOS、iPad 场景或依赖。已核对 [Apple 的必要原因 API 说明](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api)，本地开发包未新增隐私清单。发布审计及归档仍须独立进行。

## 复查

在新的基线副本中构建。最后一条使用两扇独立临时窗口，需要宿主现有辅助功能和屏幕录制授权。默认不会向 Codex 发送请求。配对测量另需传入已核对的旧版核心路径，省略时少一项。

```bash
swift test
bash scripts/test-codex-flow.sh
bash scripts/test-codex-exit.sh
XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_quick_preview.sh
app="$PWD/build/CodexTasks-dev.6/XYZLCU Quick.app"
"$app/Contents/MacOS/XYZLCUAgent" --selftest
XYZLCU_TEST_CODEX=0 python3 -B scripts/identity_integration_test.py "$app/Contents/Helpers/xyzlcu-core" --quick-actions
```
