# Safari 网页读取与操作验证 · 2.0.0-rc.5（49）

2026-12-29，本地候选，基于 main 5069c01 和 RC4 工作区。临时签名，未公证，未发布。

## 使用

启动同一版本的 MCP 核心。开发验证可在仓库根目录执行 `XYZLCU_DAEMON=0 build/Skydive-RC5/xyzlcu-core mcp`。通过 MCP 客户端查看 tools/list，确认 observe 和 act 均有 wait_for，act 有 expected_title，check 有 probe_window。旧进程可能忽略新参数，不能只看磁盘文件版本。

先检查 focus_status 和 lock 状态，列出 Safari 窗口，按真实 ID 绑定目标并核对 session、windowId、available。不要覆盖已有会话。结束时只释放仍属于自己的绑定。下面是独立的工具参数示例。

- 只读报表时给 observe 传 `{"wait_for":"下载量","min_texts":3,"stable_ms":600,"timeout_ms":6000,"snapshot":true,"max":200}`。按当前页面选实际正文标记，检查 web.texts 的表头、单位、日期、行数及合计。命令行对应 `xyzlcu observe --wait-for 下载量 --min-texts 3 --stable-ms 600 --timeout-ms 6000`。
- 检查树可用 ax 的 `{"focus":"web","text":true,"max":250,"depth":32}`。CLI 的 dump 与 ax 共用权限和范围检查。max 触发紧凑输出。不能从截断结果推断唯一性或授权操作。
- 仅在自有示例页面，先对完整的 observe 结果预览目标，假定本次返回编号为 7，按钮标题为 Load totals。act 示例为 `{"ref":"#7","action":"press","expected_title":"Load totals","wait_for":"Monthly downloads","stable_ms":450,"min_texts":3,"timeout_ms":5000}`。每次使用最新编号和准确标题。基线已含结果文字、目标不在网页中或标题变化时拒绝。出现 WEB_RESULT_UNCERTAIN 表示已发出点击而未确认新文字，禁止重放。先独立核查。超时后旧引用不能作为后续授权。
- check 的 `{"permission":"screen-recording"}` 只预检。需要实际检查时，在已授权的目标窗口显式增加 `"probe_window":true`。仅在内存中尝试小尺寸窗口截图，不返回图像。以 windowCapture.verified 判断本次探测，screenRecordingPreflight 只记录预检结果。拒绝、超时、不可用和权限变化分别报告。检查 responsibleProcessInfo 所示宿主，禁止自动改授权。

## 设计与限制

- 对照 [OpenAI Skydive 的用户控制说明](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows)，保留预览、用户接管和停止路径。将一次操作的基线、点击、等待和回读放在一次工具调用内。未做跨产品速度或成功率对比。
- 已安装 RC3 在临时窗口复现 act 自身遇到 SESSION_TRANSACTION_BUSY。沿用 main 已有的锁重入修复。真实应用或会话占用时，仍在投递前拒绝。RC4 的 ax --focus web --max 250 --text 会要求给 --text 传值，本次修正布尔参数解析。
- 只采样可访问性树中单个网页区域的静态文字，包括已暴露的屏外内容。排除工具栏及编辑字段。限 5000 节点、深度 64、每层子项 256、1500 条文本、单条 8 KiB、总计 128 KiB。缺失、多个网页根、超预算和未稳定的结果不能判定数据不存在。
- 标记按单条正文包含匹配。至少三次有时间间隔的相同 UTF-8 文本，默认 400 ms，范围 100 至 3000 ms。默认超时 5000 ms，范围 250 至 12000 ms，必须大于稳定期。min_texts 默认 1，最大 1000。超时为协作式，无法中断同步 AX 调用。长时间占位、虚拟滚动、画布和持续变动的页面仍可能影响判断。稳定文字不能证明服务器已完成交易。
- [Core Graphics 预检](https://developer.apple.com/documentation/coregraphics/cgpreflightscreencaptureaccess()) 与 [ScreenCaptureKit 实际拒绝](https://developer.apple.com/documentation/screencapturekit/scstreamerror/code/userdeclined) 单独处理。拒绝分支通过构造错误验证，未撤销真实系统权限，未验证无权限主机。

## 本地验证

- macOS 27.3，Apple Silicon，Xcode 27.3，Swift 6.4.4。分别运行 swift test 和 swift test -c release，各 660 项，均无失败。CLI 与 MCP 自检 159 项，身份与传输断言 68 项，MCP doctor 通过。scripts/test-task-stop.py 用 --core 指定双架构核心，直连和另加 --daemon 各 81 项通过。
- 运行 `python3 -B scripts/identity_integration_test.py build/Skydive-RC5/xyzlcu-core --web-read`，在隔离用户目录和自有窗口核对 WebKit 正文、屏外内容、参数、无焦点、内存截图、真实互斥锁和网页事件，共 11 项通过。模拟报表先显示 0，180 ms 后更新至 42，DOM 计数只收到一次点击。未见目标文字后保留不确定结果。重新观察超时后旧引用已失效。
- 同一脚本分别传 --web-controls 和 --focus-reads，通过 12 和 10 项。--focus 首轮 20 项通过，因遮挡跳过边框位置。复测 21 项通过，含边框跟随和隐藏还原，期间桌面变化，跳过首轮已通过的指针与前台比较。两轮均无失败。
- Safari 真实 App Store Connect 趋势页只读。Debug 首次校验错误假设 7 行，改为连续排名及独立完整 AX 树比对后，8 行一致，5 次采样约 694 ms。双架构复测时，旧标记“前 30 天”两次等待超时。独立读取当时有 7 行且标记已不在树中。双架构最终复测用当前表格首行作为标记，5 次采样约 729 ms，142 条正文中读到 7 个不同的应用，连续排名与另一次完整 AX 读取一致。已释放绑定。未改变日期、点击业务按钮或写入账号。测试数据未附账号明细。
- scripts/test_unified_app.py 校验归档标识、资源和内嵌核心。解包比对一致，通过 codesign 严格签名验证、App --selftest 和 --selftest-unified。App、CLI、核心均有 arm64 与 x86_64 切片。未在 Intel、最低 macOS 13 或其他机器实跑。macOS AppKit 项目不涉及 iPad 与 UIScene。归档未见独立 .xcprivacy，正式分发前仍需复核隐私清单和公证。
