# XYZLCU 2.0.0-rc.4 本地验证记录

2026-12-29 · macOS 27.3 arm64 · Xcode 27.3 (27C47) · macOS SDK 27.3 · Swift 6.4.4

本轮复现了一个竞争条件。用户已经开始拖动另一个窗口时，旧的本地构建仍会向后台窗口发完剩余拖动。RC4 在同一场景中让出了鼠标。最初用户桌面上的具体冲突没有现场录制，不能由一次对照确定唯一原因。

## 版本和边界

- 源码基线为 `main` 的 `5069c0131126ecc11cdd97030666e9c8c3ab8270` 加本地修改。保留了开始本轮前的 69 个改动文件。对照构建是本地 `build/Skydive-local`，不能把测量结果直接归到公开的 RC3 包上。
- 已发布的 `v2.0.0-rc.3` 标签 `517deffe4c24da2d34247a51bb51151d886f40ed` 通过候选基线检查。原 `HEAD` 检查失败，`Sources/xyzlcu/PreviewCommands.swift` 在已有 RC3 版本下继续变动。本地候选因此单独使用 `2.0.0-rc.4`、短版本 `2.0.0`、构建号 `48`。没有重打标签、发布或更新稳定版。
- [OpenAI 的 Skydive 操作说明](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows)是交互参照。这里验证了顶部拖动、松手停靠、进度条和 Stop，以及用户重新操作时的让行。XYZLCU 保留自己的中止、重新观察和明确恢复规则，未对 Skydive 做性能对跑。
- 测试使用私有 HOME、临时 socket、测试 App 和独立进程。没有替换已安装的 RC3（47），没有修改真实授权、登录项、MCP 配置或常驻服务。没有向真实文档或在线服务发送测试操作。

## 窗口和鼠标

| 场景 | 观察与结果 |
| --- | --- |
| 用户先按下 | 真实 AppKit 标题栏，合成拖动 6 步，横移 17 点。按住时竞争的 PID 拖动和 AX `movewin` 都被拒绝。抬键和指针复位均由测试程序确认。 |
| 后台拖动已经开始 | 先向测试接收端发送一次按下，设定总长 2400 ms、2 步。另一空白窗口随即开始标题栏拖动。旧本地构建约 2406 ms 后退出 0，接收端记录 `down, drag, drag, up`。RC4 在接管后约 43 ms 返回 6 和 `POINTER_IN_USE`，接收端仅记录 `down`，标题栏仍移动 17 点，指针复位。 |
| 面板和进度条 | 原生窗口测试各拖动一次。最终一轮主面板位移 (−44, +9)，进度条 (+44, +9)，单位为点。均在松手后停靠，按键释放和原指针位置检查通过。 |
| 松手时窗口末帧延迟 | 早先一次原生复测仅观测到 (−36, 0)，停靠失败。另用固定时序让首个松手样本只有 18 点，低于 24 点阈值，旧逻辑复现漏停靠。修复后进度位置测试 18 项通过，包括迟到的窗口位置、新按下打断和取消路径。 |
| 屏幕布局变化 | 给真实面板注入按键状态和可用屏幕几何。旧实现松手后仍有 200 点在屏幕外，直到下一次通知。新实现通过 10 项，包括 16 次通知合并、松手后重新计算、宽度 492 调整为 468、弹窗关闭、隐藏和重开。首次测试错误地要求 Stop 后隐藏结果，已改为检查保留的回执。未做真实外接屏热插拔。 |
| 显式移动窗口 | 冷启动和独立守护进程各 10 项。每次有 3 个自有窗口，独立读取 NSWindow 几何并核对两个对照窗口。重名、参数错误、屏幕空隙、范围限制和事务占用均拒绝。位置、单轴尺寸、组合调整均检查回读。要求宽 130、系统约束至 280 时返回 `WINDOW_MOVE_UNVERIFIED`。 |
| PID 输入与只读检查 | 两种运行方式各覆盖 9 项指针、3 项按键、4 项拒绝和 2 项只读规划。观察的是测试进程的事件队列，未测试真实键盘输入或任意第三方应用。 |

`PointerRuntime.swift` 和 `StrokeRuntime.swift` 在按下、悬停、采样间隔、释放等边界检查竞争，长等待分成约 50 ms 以内的小段。PID 路径不能把按下的物理按钮当成自己的。全局手势只能排除自身当前送出的按钮。策略拒绝后不再补发事件，单纯超时的配对释放仍需通过范围检查。已发出的事件无法撤销。这里记录的是单次本机耗时，不能作为最坏响应时间。

`QuickActionDock.swift` 保留 AppKit 原生拖动。优先处理同一窗口的松手事件，并等待连续两次位置一致。系统消耗该事件时，在观测到无按钮约 70 ms 后允许回退，松手后等待位置稳定的预算为 200 ms。新的按下、Option 或 Control、尺寸变化及无效窗口会取消停靠。屏幕恢复在主线程隔离的任务中每 50 ms 重新判断，单次轮询最多 45 秒。附属表单改由关闭通知唤起，隐藏时取消任务。

`movewin` 在写入前检查参数、唯一窗口、身份、范围、并发事务和可见性。允许负坐标。移动过渡帧与目标帧都需让顶部在任一单块屏幕内保留至少 32 × 16 点，小窗口按自身尺寸取小值。此处使用显示器边界，无法证明抓取区域一定未被菜单栏或其他窗口遮挡。早期测试遇到 AX 和窗口服务器更新不同步，现仅在读数仍为旧值或预期值时做最多 5 次回读，间隔 16 ms，不重复写入。另一次尺寸错误被目标变动遮盖，已提前检查尺寸。`verified` 只证明此次几何回读，后续拒绝可能发生在部分写入之后。

## 队列中途接管

一次测试先让同一任务真实移动共享指针，两个位置相距 136 点。在 1600 ms 等待开始约 180 ms 后，测试程序把指针移回原位。下一步刻意设计为可识别的失败操作。旧本地构建仍等待约 1404 ms 并执行下一步，退出 4。下表从复位到收到结果计时，均未进入下一步。

| 路径 | 本次耗时 | 接管结果 |
| --- | ---: | --- |
| `batch` | 26 ms | 退出 6 |
| `run` 经独立守护进程 | 20 ms | 退出 6 |
| `plan` | 22 ms | 退出 6 |
| MCP 批处理经独立守护进程 | 25 ms | 工具 `isError=true` |
| MCP 计划经独立守护进程 | 17 ms | 工具 `isError=true` |

- 上述路径均返回 `USER_MOUSE_OVERRIDE`，保持停止直至隔离测试显式重置。MCP 宿主正常退出 0 与工具操作失败可以同时成立。另在空白窗口内合成 1 像素滚动，收到 `INPUT_DURING_WAIT`，当前队列中止，无持久停止标志。新任务不沿用旧任务的指针位置。
- 同一任务只传递最近实际发出的共享指针位置，嵌套命令和跨进程等待使用限长、校验过的记录。MCP 的移动回执丢失或仅返回 `ok` 时，返回 75 和 `POINTER_RECEIPT_UNCERTAIN`。不能用当前指针位置补写回执。9 项畸形记录和两种模拟守护进程响应都检查了异常后的隔离与不重放。
- 只有已经移动共享指针并启用相关保护的任务，才在显式睡眠、数字等待、选择器、文本等待和计划轮询中检查输入变化。使用按键按下、鼠标按下和滚动的事件计数，不记录键值。计数无法区分人和其他程序。检查间隙以及同步系统调用中的短暂变化仍可能遗漏。
- 两个独立测试 App 中，只允许前台 App 时，另一个覆盖命中点的 App 触发 `SESSION_SCOPE_APP_DENIED`，无输入创建或发出。仅在测试配置允许两者后才验证接管，约 34 ms 返回。早期测试无法确认前台身份时跳过了派发，随后使用单独的空白前台测试 App 完成验证。窗口归属检查只是当次采样。

## 剪贴板和回放

在独立命名的 `NSPasteboard` 上复现了旧恢复逻辑覆盖新复制内容的问题。对照代码仅替换剪贴板实例。新实现先检查读写条件和快照完整性，再在暂存、菜单动作和恢复边界检查 `changeCount`。即使用户重复制相同文字也保留新内容。快照限制为 256 项、2048 个类型和 64 MiB。独立剪贴板 5 项用例通过。系统没有跨应用原子比较并写入的承诺，检查和写入之间仍存在竞争窗口。未改动真实通用剪贴板或测试真实应用粘贴。

按键回放校验配对，只接受已有按下对应的重复事件，保留禁用按键选项和满足条件时的逆序释放。没有向真实系统键盘回放。

## 回归结果

| 检查 | 本地实测 |
| --- | --- |
| SwiftPM | Debug 654 项、Release 654 项，均为 0 失败。SwiftPM 覆盖策略和核心相关模块，AppKit 界面另行构建和测试。 |
| CLI、C 客户端、MCP | 核心自检 154 项，身份与传输 68 项，MCP doctor、注册配置和客户端路由测试通过。只使用测试配置。 |
| 超时和异常数据 | 传输、命令和批处理 37 项通过。模拟守护进程测试起初把空探活连接当请求，并继承过测试停止状态，隔离状态、区分空连接后复测通过。 |
| 并发和中止 | 冷启动和独立守护进程各 81 项，另重复原有各 18 项对照子集。6 个并发写入者、3 个 socket、12 轮设置写入均完整，未见丢失或错误。 |
| 版本、策略与 OCR | 版本检查 8 项，两组 Foundation 策略各 27 项，实际运行系统为 macOS。Vision 成功识别内存图片 `HELLO VISION`，捕获错误、慢捕获和识别过期分别按预期返回错误。 |
| 离线 AppKit | `--all` 完成 37 组，输出 279 条 PASS。3 个 90 秒到期用例分别用时约 90.05、90.05、90.12 秒。先前一次运行中输入法服务产生 3 条通信告警，所在组 11 项通过，最后一轮未复现。未验证真实的多种输入法。 |
| 退出 | 空闲、解析中、执行中、已停止、拒绝首次退出和迟缓子进程 6 种情形通过。迟缓用例在 2514 ms 时仍有待确认状态。测试使用自动到期的本地替身，不能据此保证实际工作进程都已退出。 |
| 面板验收的编译清单 | 独立验收最初缺少 `QuickActionDock.swift`，复现 `QuickWindowDock` 类型缺失。补齐后，离线、本地模拟计划和外部计划这三套 Swift 6 配置均通过类型检查，未触发外部计划请求。 |
| 屏幕恢复专项 | 离线套件跑完后，将 23 个宽度、12 个高度、3 个原点和 5 个偏移形成的 4140 组计算加入 `--screen-recovery`，独立复跑 10 项通过。验证主面板把手、进度条右侧控制区域和上边缘，确认相同通知再次到达时位置不继续漂移。 |
| 原生独立面板 | 常规路径 57 项、本地固定计划 36 项，均 0 跳过、0 失败。两组有重复用例。测试窗口整窗及区域 OCR 与 AX 目标相符。审核后移动窗口、增加同名按钮、关闭管道、替换步骤或超过有效期均阻止旧确认。固定计划第一次确认后执行两次预览过的操作，另一份三步计划在完成 1/3 后停止，计数器在后续两秒内不再增加。 |
| 原生菜单 | 自有后台 App 9 项通过，0 跳过。菜单和菜单快捷键按独立计数分别触发一次，重名及 2100 项超宽菜单拒绝，未向真实应用发送按键。 |

## 构建和交付

SwiftPM 工具版本为 5.9，未引入新依赖或锁文件。主程序使用原有 AppKit 和 Swift 6 构建脚本，UIScene 和 iPad 多窗口不适用。检查了仓库的脚本和 `.github`，当前没有工作流可替代本地 macOS 验收。

在私有构建目录用 `XYZLCU_SIGN_IDENTITY=- bash build.sh` 生成配套客户端和核心，再由 `bash scripts/build_xyzlcu.sh` 输出独立的单 App ZIP。停靠修复后重新构建了 App，将最终源码与构建输入逐文件比较。对最终 ZIP 独立解压后核对了唯一应用、资源、版本、标识符、内置核心、严格签名与全部架构。内置核心和交付的 `xyzlcu-core` 字节相同。应用、核心及 C 客户端的 arm64 和 x86_64 各切片最低系统均为 macOS 13.0。应用 `--selftest`、`--selftest-unified` 均通过，包括 12 种语言、停止、菜单、任务切换和失效控件拒绝。

| 本地文件 | SHA-256 |
| --- | --- |
| `XYZLCU-2.0.0-rc.4.zip` | `94bb919ce88de5de2181c807c78a08c271b7667e95e492c813e16c6c2b7ae3ad` |
| `xyzlcu` | `56929b672aa8c2be2498c183a8c9f74cd8a8926bad97882470fd13811cbb0b80` |
| `xyzlcu-core` | `1c992990f8dcdc7993d019364bf1655798ec792e90450c52003fc28ccde0b3f3` |

这是本地 ad-hoc 签名包，未公证。没有生成 Xcode `.xcarchive` 或提交商店，Intel 和 macOS 13 运行时未实测。最终应用中没有 `PrivacyInfo.xcprivacy`。正式分发前仍须根据最终二进制与目标渠道审查[隐私清单](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files)和[需说明理由的 API](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api)。签名结构和本地摘要校验不能证明发行者身份。

## 本地试用

1. 核对 `build/Skydive-RC4/SHA256SUMS`。先确认现有任务和未确认回执，正常停止或完成任务，退出旧版菜单栏程序。不要强制终止工作进程。将 ZIP 解压到单独的目录，保留原版，按 macOS 正常启动流程打开新副本。若系统拒绝运行，保留诊断，不绕过系统保护。
2. 核对显示的开发版本为 `2.0.0-rc.4`。用本地练习任务检查主面板的顶部把手和图标，收起为进度条后拖动空白区域。预期松手后才靠近顶部左、中、右停靠点，按住 Option 可以自由摆放。Stop 应结束任务并保留完成情况。普通应用窗口应能手动拖动。
3. App ZIP 内含自己的核心。另行使用 CLI 或 MCP 时，让配套 `xyzlcu` 和 `xyzlcu-core` 放在同一目录，避免连接旧版常驻服务。单独打开 App 不会更新已连接的客户端。需要回到原版时，结束候选任务并正常退出候选，再打开保留的原版。遇到已派发或状态不明的结果，先独立核对目标，不要自动重试。

## 开发者复验

从项目根目录执行，使用本轮交付的二进制文件。第一组只做检查和本地测试。验证其他构建时，请使用该构建自己的校验清单。

```bash
set -eu
pair="$PWD/build/Skydive-RC4"
core="$pair/xyzlcu-core"
(cd "$pair" && shasum -a 256 -c SHA256SUMS)
python3 -B scripts/test_unified_app.py "$pair/XYZLCU-2.0.0-rc.4.zip" "$core"
swift test
swift test -c release
XYZLCU_IDENTITY_TEST_CORE="$core" bash scripts/selftest.sh
python3 -B scripts/test-task-stop.py --core "$core"
python3 -B scripts/test-task-stop.py --core "$core" --daemon
python3 -B scripts/test-task-stop.py --core "$core" --scope-writers
python3 -B scripts/transport_deadline_test.py "$core" "$pair/xyzlcu"
bash scripts/test-vision.sh
```

以下测试会显示临时窗口。需要空闲桌面和已有的辅助功能权限，测试窗口 OCR 还需已有的屏幕录制权限。仅在专用的本地测试环境内逐条执行。`--all` 包含真实等待和离线定时用例，不包含下面单列的原生拖动。每次运行独立面板验收前指定一个新报告目录，避免覆盖旧证据。

```bash
set -eu
pair="$PWD/build/Skydive-RC4"
core="$pair/xyzlcu-core"
results="$(mktemp -d /private/tmp/xyzlcu-rc4-evidence.XXXXXXXX)"
echo "$results"
bash scripts/test-codex-flow.sh --screen-recovery
bash scripts/test-codex-flow.sh --progress-position
bash scripts/test-codex-flow.sh --all
bash scripts/test-codex-exit.sh
XYZLCU_TEST_CODEX=0 XYZLCU_TEST_SAMPLE_PLAN=0 XYZLCU_INTEGRATION_REPORT="$results/quick.json" \
  python3 -B scripts/identity_integration_test.py "$core" --quick-actions
XYZLCU_TEST_CODEX=0 XYZLCU_TEST_SAMPLE_PLAN=1 XYZLCU_INTEGRATION_REPORT="$results/sample.json" \
  python3 -B scripts/identity_integration_test.py "$core" --quick-actions
XYZLCU_INTEGRATION_REPORT="$results/menu.json" \
  python3 -B scripts/identity_integration_test.py "$core" --bounded-legacy-menu
python3 -B scripts/test-pointer-gestures.py --core "$core"
python3 -B scripts/test-pointer-gestures.py --core "$core" --daemon
python3 -B scripts/test-pointer-gestures.py --core "$core" --window-move
python3 -B scripts/test-pointer-gestures.py --core "$core" --window-move --daemon
```

最后一组会短暂移动真实指针、合成按钮或滚动事件。仅在空闲 Mac 的隔离测试桌面使用，勿与其他任务或人工输入并行。若环境校验失败或已派发的结果不确定，停止并核对窗口及回执。

```bash
set -eu
core="$PWD/build/Skydive-RC4/xyzlcu-core"
bash scripts/test-codex-flow.sh --native-dock
python3 -B scripts/test-pointer-gestures.py --core "$core" --held-drag --daemon
python3 -B scripts/test-pointer-gestures.py --core "$core" --handoff --daemon
python3 -B scripts/test-pointer-gestures.py --core "$core" --queue-handoff batch
python3 -B scripts/test-pointer-gestures.py --core "$core" --queue-handoff run --daemon
python3 -B scripts/test-pointer-gestures.py --core "$core" --queue-handoff plan
python3 -B scripts/test-pointer-gestures.py --core "$core" --queue-handoff mcp-batch --daemon
python3 -B scripts/test-pointer-gestures.py --core "$core" --queue-handoff mcp-plan --daemon
python3 -B scripts/test-pointer-gestures.py --core "$core" --queue-handoff scroll --daemon
python3 -B scripts/test-pointer-gestures.py --core "$core" --queue-handoff scope --daemon
```

## 实现依据

- Apple 说明 [NSEvent.pressedMouseButtons](https://developer.apple.com/documentation/appkit/nsevent/pressedmousebuttons) 反映当前按钮状态，独立于事件队列。因此松手状态和最后一帧的位置需要分别判断。布局恢复使用[屏幕参数变化通知](https://developer.apple.com/documentation/appkit/nsapplication/didchangescreenparametersnotification)与[附属表单关闭通知](https://developer.apple.com/documentation/appkit/nswindow/didendsheetnotification)。
- Core Graphics 提供[按钮状态](https://developer.apple.com/documentation/coregraphics/cgeventsource/buttonstate%28_%3Abutton%3A%29)和[事件计数](https://developer.apple.com/documentation/coregraphics/cgeventsource/counterforeventtype%28_%3Aeventtype%3A%29)。阈值、时间预算和接管后的处置由本项目定义。
- 指针范围与移动窗口依赖[辅助功能命中测试](https://developer.apple.com/documentation/applicationservices/1462077-axuielementcopyelementatposition)和[属性可写性](https://developer.apple.com/documentation/applicationservices/1459972-axuielementisattributesettable)。剪贴板所有权变化通过 [NSPasteboard.changeCount](https://developer.apple.com/documentation/appkit/nspasteboard/changecount) 检查。
