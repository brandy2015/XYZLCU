# XYZLCU 面板停靠、拖动与紧急停止

本地开发验证，2026 年 12 月 29 日。基于 main 的 `5069c0131126ecc11cdd97030666e9c8c3ab8270`，保留 `2.0.0-rc.3` 和构建号 47。开发包与同版本旧安装可有不同内容，请用交付目录的 SHA256SUMS 区分。

同一组 AppKit 合成拖动里，旧版主面板图标的水平位移为 0 点，修复后为 17 点。常驻进程尝试争用鼠标时，测试标题栏仍移动了 17 点。两项验证分别覆盖面板起拖和后台争用。没有证据表明旧版会拦截系统内的所有窗口拖动。

## 使用

先在仓库根目录执行 `(cd build/Skydive-local && shasum -a 256 -c SHA256SUMS)`。确认全部为 `OK` 后，等正在运行的任务完成或正常停止，退出旧版菜单栏应用。把 `build/Skydive-local/XYZLCU-2.0.0-rc.3.zip` 解压到独立文件夹，直接打开其中的 `XYZLCU.app`。可以先在没有任务时拖动横条或右键选择停靠位置，不需要发送指令。旧版和本地版都显示构建号 47，出现三个停靠菜单项可以帮助识别此次构建。

本地版的快捷面板优先使用包内核心。打开应用不会替换终端路径里的 `xyzlcu` 或切换已经运行的旧版守护进程。要单独验证命令行，请使用本文的成对程序路径。新旧应用使用同一账号的控制状态，切换前先核对是否存在未完成任务或停止标记。要回到原版，先正常退出本地版，再打开原来的 `/Applications/XYZLCU.app`。

1. 拖住主面板顶部横条或应用图标，也可以拖住紧凑进度条的图标。松手前窗口跟随系统拖动。靠近顶部左侧、中央或右侧后松手即可停靠。按住 ⌥ 可以保留自由位置。右键点击拖动区也可以选择停靠位置。
2. Codex 模式下，X 收起面板，确认期限继续计算。“停止”结束当前任务。文稿输入、暂停提示和确认按钮保留原本的交互。失去焦点会取消等待中的自动提交，已输入的补充说明仍可手动编辑。
3. 紧急停止适用于需要阻止后续派发的情况。菜单栏能收到按键时，在 1 秒内分两次按 Esc。一直按住不会重复触发。输入框有光标时优先点“停止”。全局监听依赖已有的系统授权。任务面板的停止按钮与菜单中的紧急停止作用范围不同。
4. 等待、长按、计划和批处理收到停止信号后在检查点结束。核对目标状态后再选择恢复。已投递的点击、按下或文本不能撤回，结果不明时不要自动重放。若控制文件被占用，菜单会尝试写入持续停止标记。此时常规恢复无效，先核实当前任务，再在菜单选择“重置接管 / 循环熔断”或在对应会话单独运行 `xyzlcu loop-reset`。此操作同时清除循环历史和接管标记，并恢复派发。若写入和备用标记都失败，无法保证其他进程已停，菜单会提示状态未确认。
5. 菜单提示“控制状态未确认，请检查”且某个设置不可点击时，可以用本地配套核心分别执行 `guide-mode status` 和 `session-scope status`。若返回 `GUIDE_MODE_UNREADABLE` 或 `SESSION_SCOPE_UNREADABLE`，请先保留原配置并检查 `~/.xyzlcu/guide-mode.json` 或 `~/.xyzlcu/session-scope.json`。优先恢复可信副本。显式 `guide-mode on` 能重建只读设置。`session-scope clear` 会清空应用限制、恢复剪贴板读写并移除循环历史，只有确定要重置这些限制时才使用。它与紧急停止后的 `loop-reset` 是两个不同的操作。

参照 [OpenAI 的 Skydive 使用说明](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows)中 Mac 顶部窗口、收起、停止和双 Esc 的交互。XYZLCU 保留既有快捷键、辅助功能权限、逐步确认和会话作用域。普通后台操作不会因无关鼠标移动而全部暂停，停止后不自动重新接管指针。所有时间对比均来自 XYZLCU 自身版本。

## 实现与保护边界

- 仅在可拖动控件单击按下时观察本窗口。移动满 24 点，窗口顶边距可见顶边不超过 36 点，横向距最近停靠位不超过 28 点才吸附。关闭、布局变化、其他点击和等待超时会撤销观察。浮窗折叠时保留左右停靠边，小屏和负坐标按当前屏幕的可见范围计算。
- AppKit 的[原生拖动](https://developer.apple.com/documentation/appkit/nswindow/performdrag%28with%3A%29)可能消耗抬起事件。面板使用 [pressedMouseButtons](https://developer.apple.com/documentation/appkit/nsevent/pressedmousebuttons) 的瞬时状态和最新 [visibleFrame](https://developer.apple.com/documentation/appkit/nsscreen/visibleframe) 判断停靠。没有安装拦截鼠标的过滤器。接管监听按 [NSEvent.timestamp](https://developer.apple.com/documentation/appkit/nsevent/timestamp) 和 [CGEventTimestamp](https://developer.apple.com/documentation/coregraphics/cgeventtimestamp) 的实际单位换算，排除排队时间和系统自动连发。
- 事件监听回调只登记紧急停止。核心在下一次检查或主队列回调发布状态，菜单在专用串行队列写入。调速保留当前模式和一次性许可。读取控制文件使用同一文件描述符验证普通文件、所有者、链接数、长度和 JSON，拒绝重复键和数字伪装的布尔许可。CLI 写锁等待上限 500 毫秒，菜单写入遇到争用立即报错，不能无锁覆盖或在重置失败后继续恢复。
- Guide 设置和应用范围只有在文件缺失时才使用默认值。菜单和核心共用同一套读取校验。保留旧版 `apps` 列表的识别，拒绝混合两套字段、重复键、错误类型、虚假的 `unrestricted` 和不完整的现行版本。无法核对时菜单禁用相关开关。显式修改按账号串行写入，独立套接字之间也不能互相覆盖。重置时先准备新配置，确认移除循环历史成功才发布，不会递归删除替代文件的目录。
- 紧急停止和人工接管优先于“允许一次”“拒绝后续”和“启用确认”。普通许可和恢复命令会在等待控制锁、获得锁、准备发布后复核期限。重置先准备完整的新状态，最后才移除旧标记。如果移除后发布失败，会尝试重新写入停止标记。接管监听仍能在被打断的命令到期后申请停止。
- 等待使用单调时钟，每段最多 50 毫秒。当前命令、上级命令和工作进程已有的期限仍然有效。后台键盘输入绑定原始进程、启动身份、窗口及适用的编辑区。仅期限耗尽时允许在目标和授权仍有效的前提下尝试一次配对松开。停止或目标变化后不会强发后续事件。同步系统调用、进程调度和文件系统等待不受 50 毫秒上限保证。
- 计划启动前校验等待参数和正则。轮询不复用旧窗口缓存。[窗口列表](https://developer.apple.com/documentation/coregraphics/cgwindowlistcopywindowinfo%28_%3A_%3A%29)不可用、辅助功能读取不完整、候选不唯一时，不能据此认定目标已经消失。批处理中的 `--continue-on-error` 仅允许已知的普通命令错误继续。权限、锁屏、结果不明、接管和超时均终止队列。CLI 失败摘要及 MCP 步骤标题不再附整行输入参数。

## 修改位置

`build/Skydive-local/XYZLCU-Skydive-files.zip` 包含 55 份修改文件和 14 份新增文件的完整内容。`文件与行号.md` 按源码包的行号定位每一处修改。需要将本轮累计变更用于另一份基线代码时，可以解压源码包到对应路径，或在干净的上述提交上应用 `XYZLCU-Skydive.patch`。当前工作区已包含这些修改，无需重复应用。

下表按相对路径列出累计改动，源码包包含完整文件。首轮与第二轮的拖动、鼠标配对和回放细节见[起拖对照](WINDOW_DRAG_20261228.md)和[并发拖动与超时](WINDOW_DRAG_20261229.md)。

| 目录 | 文件与位置 |
| --- | --- |
| Integrations/AgentControlCenter | `QuickActionDock.swift` 的 `QuickWindowDock`，`QuickActionView.swift` 的面板和拖动区，`QuickActionCompact.swift` 的进度条与位置计算，`QuickActionController.swift` 的显示、屏幕变化及折叠，`main.swift` 的布局自检 |
| 同上 | `ControlCenter.swift` 的菜单写入、辅助进程、状态刷新及退出等待，`EscapeMonitor.swift` 的按键时间，`build.sh` 的共享存储源码清单 |
| Integrations/AgentControlCenter/Resources | ar、de、en、es、fr、it、ja、ko、pt-BR、ru、zh-Hans、zh-Hant 下的 `.lproj/Localizable.strings`，停靠菜单、操作提示和控制失败提示 |
| Sources/IdentityProof | `AgentControlCenterState.swift` 的模式优先级，`AgentControlStorage.swift` 的文件读写、锁和停止标记，`EmergencyStopPolicy.swift` 的双 Esc 及队列终止，`LocalPlanPolicy.swift` 的参数校验，`MCPDoctor.swift` 的诊断遍历预算，`StrokePathPolicy.swift` 和 `ReplayInputPolicy.swift` 的鼠标序列校验 |
| Sources/xyzlcu | `main.swift` 的输入发送、命令执行、批处理及回放，`PointerRuntime.swift` 和 `StrokeRuntime.swift` 的鼠标手势，`KeyboardRuntime.swift` 的按键接收者，`CommandDeadlineScope.swift` 的等待及写入检查 |
| Sources/xyzlcu | `AbsorbedRuntime.swift` 的被动监听和接管信号，`AgentControlRuntime.swift` 的授权及状态，`PrivateRecord.swift` 的私有文件发布，`BreakthroughRuntime.swift` 的重置，`GroundingRuntime.swift` 的检查点，`LiveBridgeRuntime.swift` 的 Esc 采样，`PlanRuntime.swift` 的步骤和轮询，`ClickSelectorRuntime.swift` 的有界检索 |
| Sources/xyzlcu | `BrowserDOMRuntime.swift`、`MobileControlRuntime.swift` 和 `LiveStreamRuntime.swift` 传播读取错误。浏览器与移动设备回执复用本次准入时核实的 Guide 状态，避免在动作完成后读到不同设置 |
| Sources/client | `xyzlcu.c` 的延迟环境变量转发 |
| Tests/IdentityProofTests | `AgentControlCenterStateTests.swift`、`AgentControlStorageTests.swift`、`EmergencyStopPolicyTests.swift`、`LocalPlanPolicyTests.swift`、`StrokePathPolicyTests.swift`、`ReplayInputPolicyTests.swift`、`MCPDoctorTests.swift`、`CaptureFrameStateTests.swift`，覆盖授权和输入边界、遍历上限及帧生命周期 |
| scripts | `test-task-stop.py`、`test-pointer-gestures.py`、`test-codex-flow.sh`、`test-codex-exit.sh`，覆盖实际命令行、MCP、窗口、菜单和退出 |
| scripts/fixtures | `PointerFixture.swift`、`PointerHoldFixture.swift`、`QuickActionFlowFixture.swift`、`QuickCompactChecks.swift`、`QuickActionQuitFixture.swift`、`QuickPlannerStub.c`，提供隔离接收端和确定性模拟 |
| 仓库和文档 | `README.md`、`README.zh-CN.md`、`codex.md`、`docs/CODEX_REUSE.zh-CN.md`、本文件及前两次窗口拖动记录 |

## 复现与实测方法

以 `build/WindowDrag-optimized/xyzlcu-core` 为对照。`scripts/test-task-stop.py --comparison` 的 18 项基准覆盖五种队列的等待中断和普通错误、三个排队恢复场景、三种控制状态、计划期限及下一请求。旧版 14 项失败。计划在先前步骤失败后仍可能返回成功，批处理中紧随停止的恢复命令也可能重新放行。

每个中断样本请求等待 1800 毫秒，约 250 毫秒后在隔离目录原子替换接管标记，再计时到响应读取完成和进程退出。`batch` 使用鼠标接管标记，另四条路径使用双 Esc 标记。脚本还核对队列停在第一步，分别检查 CLI 退出码和 MCP 的 `isError`。该测试测量软件收到信号后的等待，未覆盖实体按键、系统监听、网络或模型响应。

独立故障注入还复现了延迟恢复。锁被占用 320 毫秒时，原逻辑将期限仅 100 毫秒的 `agent-control resume` 提交为成功，状态变为 `open`。修正后返回 75 和 `COMMAND_DEADLINE_EXPIRED`，保持 `stopped`。停止状态下先调用 `confirm-on` 再调用 `allow` 也不会给出一次性许可。

### 冻结源码构建的结果

基准旧版为一次独立运行。新版两种启动方式的每项各测 5 次，下表为中位数和最小到最大值，单位为毫秒。测试中的进程启动、计时相位和机器负载会影响数值。

| 入口 | 上一版独立单次 | 新版独立 | 新版带隔离常驻进程 |
| --- | ---: | ---: | ---: |
| CLI run | 1569 | 38（28–55） | 24（18–25） |
| CLI batch | 1568 | 23（4–27） | 23（22–26） |
| CLI plan | 1565 | 28（20–52） | 29（18–55） |
| MCP batch | 1572 | 40（5–52） | 30（21–41） |
| MCP run_plan | 1563 | 23（6–33） | 32（30–39） |

50 个新版样本全部在第一步停止，合并中位数 27.5 毫秒，范围 4–55 毫秒。每种模式先跑 67 项用例，再各跑 4 轮 18 项对照用例。包括过期恢复、排队恢复、长轮询、标记损坏、链接、管道、重复键、一次性许可及拒绝时的参数隐私。新旧版本的时间只用来描述这台机器上的观测。

交付版独立和常驻模式各通过 67 项停止与设置检查，含 4 项独立套接字测试。第二会话的本地状态保持 `open` 时，账号级紧急停止、拒绝和人工接管仍能中断等待。账号级控制文件损坏也会阻止这个会话继续操作。第二会话单独执行，避免触碰机器原有的套接字和用户数据。

进一步在临时目录中写入 `{"malformed":42}` 或创建同名管道。修正前，`session-scope status` 返回成功、应用不限、允许剪贴板读写，`guide-mode status` 返回成功且只读关闭。修正后，两条查询都返回 6，分别报告 `SESSION_SCOPE_UNREADABLE` 和 `GUIDE_MODE_UNREADABLE`，紧急停止仍能进入 `stopped`。旧版 `apps` 清单上用两条套接字路径并发启动 4 个写入进程，原有应用、新增的 4 个应用和原剪贴板限制全部保留。已持锁时，设置变更超时会保持旧值。用含文件的目录替代 `action-loop.json` 时，重置返回 `SESSION_HISTORY_RESET_FAILED`，目录、文件和原应用限制都还在。所有故障仅施加于一次性测试目录。

`--scope-writers` 另外执行了 12 轮并发对照。每轮 6 个进程通过 3 个不同的套接字路径访问同一测试账号，5 个增加应用，1 个关闭剪贴板读写。各轮轮换启动顺序，最后核对原有应用、所有新增应用、两个剪贴板开关、限制标记和文件权限。`WindowDrag-optimized` 在本次实测中 12 轮都以成功退出，但最终状态不完整。交付版 12 轮都完整保留，未出现错误退出。并发调度不同可能改变旧版复现率。

本机为 Apple Silicon，macOS 27.3，Xcode 27.3，Swift 6.4.4。SwiftPM 清单使用 5.9 工具版本，应用构建使用 Swift 6 语言模式。Debug 和 Release 分别执行 635 项 XCTest，均为 0 失败。核心自检 144 项，另有 68 项结构化身份和传输断言、MCP Doctor、25 项传输与期限检查、8 项版本元数据测试。两套纯 Foundation 脚本在这台 Mac 上各通过 27 项，未在 Linux 运行。12 种语言的 5 个新文案键均唯一且非空。

### 构建与范围

`XYZLCU-2.0.0-rc.3.zip` 的 SHA-256 为 `c0390d95fa518abd7214d601e5c960fbb84eea65a4eac8ff1c8ced0e8a92ba76`。解压验证单一 XYZLCU.app，资源与源码一致，内嵌 `Contents/Helpers/xyzlcu-core` 与独立核心逐字节一致。应用、客户端、核心的 arm64 和 x86_64 切片均通过本机签名校验，最低系统标记 13.0，构建 SDK 27.3。仅在本机 Apple Silicon 环境运行，不代表已在 Intel 或 macOS 13 实机验证。

本次使用本地 ad-hoc 签名，没有更换系统安装、注册登录项、修改权限、升级依赖、推送或发布。项目为 macOS AppKit 和命令行，不涉及 iPad 或 UIScene。检查了 Info.plist 的辅助功能用途说明、包内容和工程配置。工程及包中未见 `PrivacyInfo.xcprivacy`，本次没有增加麦克风或其他权限项。没有生成用于商店提交的归档或执行公证，未验收正式分发的隐私合规性。未调用真实 Codex 或录音服务。

### 界面和输入验证

从最终压缩包解出的程序分别运行 `--selftest` 和 `--selftest-unified` 均通过，涉及 12 种语言、430 和 588 点主面板、324 和 376 点紧凑进度条、菜单操作、草稿输入和统一启动。测试副本查询登录项返回 `notFound`，未注册登录项。早期自检报告 `draft grip 430.0`。草稿测试当时只创建了视图，缺少窗口安装的停靠菜单。修正测试装配后，菜单标题、动作、目标对象、实际命中位置、首击和拖动能力均需通过。

`--progress-position` 通过 14 个位置场景，包括负坐标屏幕、窄屏、右键位置、⌥、折叠、重新打开和屏幕状态变化。`--native-dock` 在测试窗口上模拟了两次原生拖动。主面板横条位移为（−44，+9）点，进度条为（+44，+9）点。两次均检测到松键和恢复指针，没有启动规划。该测试使用实际面板类和隔离规划器，未通过安装版连接真实服务。

离线面板测试早期在不同阶段出现失焦。`--return-progress` 的偏好切换场景失去键盘焦点后，任务保持暂停，没有新请求。单独复测和后续整组复测都通过了 8 个场景。一次完整的 `--all` 运行有 35 组通过，补充说明倒计时在 77.25 秒时失焦，原文保留，请求数为 1，未到自然超时。另两项 90 秒倒计时分别在约 90.11 秒和 90.14 秒结束。保留测试失败，不把失焦当作自然到期，也没有让应用自动夺回焦点。

此后单独执行 `--guidance-expiry`，89.92 秒后自然到期。共采样 90 次，观察到 1:30、1:00、0:59 和 0:01。到期时编辑区仍有焦点，说明未丢失，任务继续暂停，仍然只有 1 次请求。

最终按顺序独立运行 `bash scripts/test-codex-flow.sh --all`，进程返回 0，报告 `COMPLETE 36 offline suites`。三项倒计时分别为 89.97、90.32 和 90.13 秒，隐藏面板的短倒计时为 19.99 秒。该轮未在失败时重试。期间系统文本服务打印了 5 条 `TSMSendMessageToUIServer` 通信失败日志，测试的输入、选区、草稿和计时断言均通过。未以实体键盘或真人听写复核输入法。该脚本独立编译快捷面板源码，未链接菜单代理或执行生产 CLI。菜单和核心分别通过独立脚本验证。

独立核心和带常驻进程的客户端各通过 9 个鼠标、3 个键盘场景、4 个拒绝场景、2 个只读计划和延迟参数校验。Guide 文件损坏、只读开启、应用范围损坏或目标应用不在允许清单时，四项测试同时检查了错误码和接收端事件记录，窗口均未收到按下、移动或松开事件。对 2400 毫秒长按设置 750 毫秒的命令期限时，旧版只检查退出码，测试目标实际记录的按下到松开间隔为 2393 毫秒。加入事件时间校验后，交付版独立和常驻实测分别为 661、749 毫秒。模拟人工接管后，键盘命令从信号到退出分别为 44、48 毫秒，鼠标命令分别为 42、47 毫秒。以上为临时窗口进程队列上的合成输入，未接管其他应用。

交付版再次运行 `--held-drag`。在临时窗口的原生标题栏上模拟 6 步共 18 点的拖动，第 3 步前由隔离常驻进程尝试第二次拖动。第二次操作返回退出码 6、`POINTER_IN_USE` 和 `globalEventsPosted = 0`。原窗口水平移动 17 点、垂直移动 0 点。已确认按键松开、指针恢复且未被中途打断。这项测试覆盖本机合成拖动时的争用，不代表已经复现或排除所有应用的系统级拖动问题。

`test-codex-exit.sh` 通过菜单控制、模拟登录项、面板位置、短语、进度、停止和 6 种退出场景。模拟设置进程等待 850 毫秒期间，菜单完成停止写入，主线程继续执行 12 次定时检查。锁忙时保留停止标记，常规恢复未放行，显式重置后才恢复。损坏状态、4 个命名管道、超时和超量输出均未被误当成正常状态。两个设置同时无法读取时，两个开关都禁用并显示未确认，逐个修复后仅有效开关恢复。故意忽略退出信号的模拟进程触发了预期的清理未确认提示。应用在 2515 毫秒时结束等待，脚本核对该进程自行退出后才清理临时目录。

开发过程中一次打包因编译器检测到输入文件同时变更而终止。交付版改用固定副本，构建前后重新比较 `Sources` 和 `Integrations/AgentControlCenter`。另一次受限环境的构建报告系统宏 `_SwiftifyImport` 加载失败，已弃用。使用独立模块缓存重新构建的双架构版本没有这条警告。

### 可执行复测

从仓库根目录运行。命令使用开发包中的配对二进制，Swift 单测和临时应用可独立复测。请顺序运行界面检查，避免两个测试面板互相影响。

```bash
set -e
pair="$PWD/build/Skydive-local"
core="$pair/xyzlcu-core"
(cd "$pair" && shasum -a 256 -c SHA256SUMS)
swift test
swift test -c release
bash scripts/linux_absorbed_policy_test.sh
bash scripts/linux_breakthrough_policy_test.sh
python3 -B scripts/test-task-stop.py --core "$core"
python3 -B scripts/test-task-stop.py --core "$core" --daemon
python3 -B scripts/test-task-stop.py --core "$core" --scope-writers
for round in 2 3 4 5; do
    python3 -B scripts/test-task-stop.py --core "$core" --comparison
    python3 -B scripts/test-task-stop.py --core "$core" --daemon --comparison
done
python3 -B scripts/transport_deadline_test.py "$core" "$pair/xyzlcu"
python3 -B scripts/verify_bundle_version_test.py
python3 -B scripts/test_unified_app.py "$pair/XYZLCU-2.0.0-rc.3.zip" "$core"
python3 -B scripts/test-pointer-gestures.py --core "$core"
python3 -B scripts/test-pointer-gestures.py --core "$core" --daemon
bash scripts/test-codex-exit.sh
bash scripts/test-codex-flow.sh --all
```

复测压缩包本身可使用下面的隔离命令。解压到临时目录，分别验证签名、与独立核心的一致性和两个 AppKit 入口。不会替换应用或注册登录项。

```bash
python3 -B - <<'PY'
from pathlib import Path
import subprocess
import tempfile

pair = Path("build/Skydive-local").resolve()
with tempfile.TemporaryDirectory(prefix="xyzlcu-verify-", dir="/private/tmp") as folder:
    root = Path(folder)
    app = root / "XYZLCU.app"
    subprocess.run(["ditto", "-x", "-k", pair / "XYZLCU-2.0.0-rc.3.zip", root], check=True)
    subprocess.run(["codesign", "--verify", "--deep", "--strict", "--all-architectures", app], check=True)
    subprocess.run(["cmp", app / "Contents/Helpers/xyzlcu-core", pair / "xyzlcu-core"], check=True)
    for flag in ("--selftest", "--selftest-unified"):
        home = root / flag[2:]
        home.mkdir(mode=0o700)
        env = dict(PATH="/usr/bin:/bin:/usr/sbin:/sbin", LANG="en_US.UTF-8", HOME=str(home),
                   CFFIXED_USER_HOME=str(home), TMPDIR=str(home) + "/", XYZLCU_DAEMON="0",
                   XYZLCU_AUTOSTART="0", XYZLCU_PREWARM="0", XYZLCU_SOCKET=str(home / "test.sock"))
        subprocess.run([app / "Contents/MacOS/XYZLCUAgent", flag], env=env, cwd=home,
                       stdin=subprocess.DEVNULL, timeout=95, check=True)
PY
```

下列为可选的桌面输入验证。仅在已授权且空闲的测试桌面执行。脚本会短暂移动系统指针并检查窗口归属，按键状态异常时会退出。正常使用桌面时不要同时运行。

```bash
python3 -B scripts/test-pointer-gestures.py --core "$PWD/build/Skydive-local/xyzlcu-core" --held-drag
bash scripts/test-codex-flow.sh --native-dock
```

实体鼠标和触控板验收时，在空白文档中分别测试助手闲置、任务进行中和收起后拖动标题栏。确认只有目标窗口移动，松开后能正常点按和选择文字。再分别拖动横条、应用图标和进度图标，比较按住 ⌥ 与普通松手。核对副屏断开后的可达性，以及停止后没有新的动作。以上是人工验收步骤，合成输入不能代替这部分结论。
