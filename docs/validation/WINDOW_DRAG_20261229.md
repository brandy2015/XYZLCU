# XYZLCU 窗口拖动与并发输入验证

本地开发版基于 `main 5069c01`，保留 `2.0.0-rc.3`、build 47 标记。测试环境为 Apple 芯片 Mac、macOS 27.3、Xcode 27.3、Swift 6.4.4。二进制的最低系统标记为 macOS 13.0。本轮未替换正在使用的安装版，未注册登录项、变更权限或发布。

## 复现和修复

| 现象 | 修复和对照 |
| --- | --- |
| 主面板图标拖不动 | [首轮同机对照](WINDOW_DRAG_20261228.md)中，原标题栏图标水平位移为 0。让装饰视图接受首次按下并使用 AppKit 拖窗后，图标、顶部短横条和悬浮进度图标的水平位移均为 17 点。 |
| 本地模式折叠后位置丢失 | 离线面板用例在修复前报 `local collapse lost the dragged position`。现在只为同一屏幕、同一可见区域的一次重开保留左上角，休眠、显式关闭或屏幕布局变化会作废。布局缩小时保留可触及的拖动区。 |
| 拖动已超时却报告成功 | 首轮本地核心执行 1 步、1800 毫秒的拖动，在 410 毫秒预算下立即发出终点，约 956 毫秒后返回成功。改为按下后从同一个单调时钟计时，在各步发送前等待。复测只在起点按下、松开，返回 75 和 `COMMAND_DEADLINE_EXPIRED`。 |
| 少步数掩盖越界路径点 | 对 `65,75;999,75;120,75` 指定 1 步，旧版向宽 312 点的测试窗口发送了按下、拖动和松开。新版先检查全部原始点和采样点，测试进程收到 0 个事件。 |
| 回放可跳过损坏的录制行 | 回放前检查整段 JSONL、时间、坐标、按键数值及鼠标按下和松开的对应关系。遇到损坏的行、孤立拖动、重复按下或缺少配对松开时拒绝播放。回放测试只使用构造数据和内存回调。 |

鼠标操作发起前会读取 HID 和当前会话中的左、右、中键状态。遇到已按下的按键返回 `POINTER_IN_USE`。坐标操作和鼠标回放走这项检查，纯辅助功能操作沿用原路径。回放只对自己已经发出的按下保留对应键位。显式延时及客户端转发的 `XYZLCU_DELAY` 必须是 0 到 120000 毫秒之间的有限数。全局指针坐标允许副屏的负坐标，拒绝屏幕之间的空隙。

等待中的超时或事件创建失败最多触发一次受保护的配对松开，使用最后一个成功发送的坐标。松开只可跳过期限检查。目标变化、权限失效、接管或停止信号都可能阻止后续发送。遇到这类错误，应先确认目标状态，禁止重放不确定操作。同步系统调用不能被协作式期限强制打断。

本机独立探针读取新建事件源时，初始间隔为 0.25 秒，两种过滤掩码均读到 0。显式设置后分别读回 0 秒和 7、7。Apple 文档说明默认不会抑制本地键鼠事件，因此初始读数不能证明系统曾拦截硬件输入。修改仅作用于本进程创建的事件源。参见 Apple 的[本地事件过滤](https://developer.apple.com/documentation/coregraphics/cgeventsource/setlocaleventsfilterduringsuppressionstate%28_%3Astate%3A%29)、[鼠标按键状态](https://developer.apple.com/documentation/coregraphics/cgeventsource/buttonstate%28_%3Abutton%3A%29)及[屏幕布局变更通知](https://developer.apple.com/documentation/appkit/nsapplication/didchangescreenparametersnotification)。

## 并发测试

在临时应用的原生标题栏上模拟 6 步、共 18 点的水平拖动。第 3 步前，独立常驻进程尝试对同一个测试进程发起另一次后台拖动。两次独立运行均观察到按键处于按下状态、竞争操作返回 6 和 `POINTER_IN_USE`、全局发送数为 0。原窗口水平移动 17 点，垂直移动 0 点，结束时已松键，指针回到原位。包含随本次源码交付的可选复测脚本运行一次。

其余 9 个场景使用忽略实体鼠标的临时窗口，只向测试进程的 PID 投递。接收端核对发送者、目标进程、坐标、顺序和鼠标窗口字段。滚轮在本机读到的鼠标窗口字段为 0，单独核对进程和坐标。验证位置是 `NSApplication.sendEvent`，不能由此推断某个控件完成了业务动作。最初只在窗口层统计时没有收到记录，经检查定向事件的 `NSEvent.windowNumber` 为 0。

| 场景 | 双架构核心在本机的结果 |
| --- | --- |
| 正常 3 步 | 横坐标 40 按下，依次经过 60、80、100，在 100 松开。要求 240 毫秒，常驻和独立两次均测得 250 毫秒。 |
| 越界中间点 | 返回 4，未收到事件。 |
| 首步前超时 | 在 44 按下并松开，未发送移动。 |
| 移动后超时 | 从 48 到 88，只在 88 松开，未到达 168。 |
| 双击首次长按超时 | 只收到第一组按下和松开。 |
| 滚轮 | 在窗口相对位置 (94, 125) 收到一次事件。 |
| 正常双击 | 收到两组配对事件。 |
| 用户接管 | 在一次按下后写入隔离测试目录的模拟双 Esc 标记，未发送后续事件。常驻客户端和独立进程分别于 33、48 毫秒后退出。这两次计时不代表保证值，也未实际按键。 |
| 窗口移动 | 测试窗口在按下后自行右移 24 点，返回 `LOCATE_TARGET_CHANGED`，未继续向旧坐标发送事件。 |

两种模式都拒绝五组非法延时，随后正常命令成功。上述 9 项 PID 测试未观察到前台应用改变，正常返回的命令也未报告共享指针移动。按键检查是时间点采样，无法消除最后一次检查与系统投递之间的竞争。现有证据不足以认定所有 macOS 窗口都曾无法拖动。

## 完整文件与修改位置

源码包保留仓库相对路径。以下位置包含首轮与本轮的累计修改。

| 目录 | 文件和位置 |
| --- | --- |
| `Integrations/AgentControlCenter/` | `QuickActionView.swift` 的 `QuickPanel.reachableFrame`、`QuickPanelHandle` 与标题区布局，`QuickActionCompact.swift` 的 `QuickProgressHandle`，`QuickActionController.swift` 的显示、折叠、屏幕变更和高度更新，`main.swift` 的命中测试。 |
| `Sources/IdentityProof/` | `StrokePathPolicy.swift` 的解析、插值、分步时间与发送顺序，新增 `ReplayInputPolicy.swift` 的录制校验与配对状态。 |
| `Sources/xyzlcu/` | 新增 `PointerRuntime.swift` 的事件源、等待与目标复核。`StrokeRuntime.swift` 负责前后台拖动。`GroundingRuntime.swift` 复用接管、停止与审批校验。`BreakthroughRuntime.swift` 和 `main.swift` 将目标窗口准备集中到鼠标操作里。`main.swift` 还覆盖 `configureTiming`、`post`、`mouse`、`click`、`pidMouse`、`replaySession`、移动、滚动、批处理和核心自检。 |
| `Sources/client/` | `xyzlcu.c` 的 `FORWARDED_ENV` 同步转发延时原文，保证常驻和独立进程均能拒绝非法值。 |
| `Tests/IdentityProofTests/` | `StrokePathPolicyTests.swift` 和 `ReplayInputPolicyTests.swift` 覆盖解析、边界、中断和拒绝。 |
| `scripts/` | `test-codex-flow.sh` 更新位置场景的预期数量。`test-pointer-gestures.py` 提供独立、常驻及显式标题栏测试。 |
| `scripts/fixtures/` | `QuickCompactChecks.swift` 增加面板位置断言。`PointerFixture.swift` 和 `PointerHoldFixture.swift` 分别为后台接收窗口和标题栏冲突测试。 |
| 文档 | `README.md`、`README.zh-CN.md`、`codex.md`、`docs/validation/WINDOW_DRAG_20261228.md` 和本文件。 |

## 本机结果

- SwiftPM Debug 和 Release 分别通过 616 项。新增路径用例在修复前复现 3 个问题，修复后拖动 13 项、回放 6 项均通过。初始 SwiftPM 构建出现 `MCPDoctor.swift` 的不可达分支和 `CaptureFrameStateTests.swift` 的弱引用变量警告。这些既有位置未改动。
- 双架构核心通过 144 项自检、CLI 和 MCP 检查、68 项结构化身份及传输断言、MCP Doctor。单独运行的传输、命令及批处理期限测试通过 25 项。应用版本元数据检查通过 8 项。
- `test-codex-flow.sh --all` 一次运行完 36 组离线测试，含 10 个位置场景及实际倒计时。布局变化通过通知模拟，负坐标和小屏幕用几何数据测试。
- `test-codex-exit.sh` 的 6 种退出场景均通过。模拟拒绝中断的子进程按预期保留临时工作区，测试脚本等到它自行退出并写入完成标记后再清理。旧浮窗按钮不能停止新任务。
- 独立应用 ZIP 通过 `test_unified_app.py`。解包后，应用、内置核心、单独客户端的 arm64 和 x86_64 签名检查通过，内置核心与独立核心逐字节一致。解包后 `--selftest`、`--selftest-unified` 均返回 0，覆盖 12 种语言与两种宽度。临时构建报告登录项状态 `notFound`，不代表现有安装的状态。
- ZIP 的 SHA-256 为 `41cf4945223dfac9391bcff8d03544c2a9fe483c119f3cdef10c2567137093ab`。这是本地临时签名包，未公证，未生成 App Store 归档。工程是原生 macOS AppKit 和命令行工具，未使用 UIScene 或 iPad 窗口。源码与解包应用均未发现 `PrivacyInfo.xcprivacy`，本轮没有增加第三方依赖或变更隐私声明。参见 Apple 的[隐私清单说明](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files)。

## 构建与复测

在仓库根目录使用项目工具链，以下命令不会替换系统安装版。窗口测试需在已有辅助功能权限的测试会话里执行。

```sh
swift test
swift test -c release
XYZLCU_SIGN_IDENTITY=- ./build.sh
bash scripts/selftest.sh
python3 -B scripts/transport_deadline_test.py build/xyzlcu-core build/xyzlcu
python3 -B scripts/test-pointer-gestures.py
python3 -B scripts/test-pointer-gestures.py --daemon
bash scripts/test-codex-flow.sh --progress-position
bash scripts/test-codex-flow.sh --all
bash scripts/test-codex-exit.sh
python3 -B scripts/verify_bundle_version_test.py
```

以下是单独的桌面输入测试。它会移动真实指针，只能在空闲测试桌面运行。开始前有 9 秒准备时间。需通过空闲、权限、按键和测试窗口归属检查。若同时操作鼠标或键盘，测试可能中止。

```sh
python3 -B scripts/test-pointer-gestures.py --held-drag
```

实体设备复测时，先在测试机打开空白文档。分别在 XYZLCU 展开、折叠和执行练习时拖动该文档标题栏，然后使用主面板图标、顶部短横条和浮窗图标拖动。应只有选定窗口移动，释放后能正常选择文字和点击按钮。将面板移到副屏后折叠，再断开副屏并唤出面板，确认拖动区仍可见。分别用实体鼠标和触控板重复。以上人工步骤、真实多屏拔插、Intel 原生运行和 macOS 13 实机尚未验证。
