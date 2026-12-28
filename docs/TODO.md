# XYZLCU 后台控制验证清单

本页面向复现问题的用户和维护者。想完成安装、授权或第一次后台编辑，请先看[中文操作指南](USER_GUIDE.zh-CN.md)。下表保留历史可复现检查；最新整合版本及后续验收以本页顶部清单为准。[版本更新](../CHANGELOG.md)

## GitHub 同类项目跟进 · 开发分支 2026-12-29

- [x] [带观察批次的控件编号](validation/PEER_UPDATES_20261229.md#guarded)已在两个自建 AppKit 窗口验收。稳定版与已发布预览包均未更新。
- [x] [局部变化还原](validation/PEER_UPDATES_20261229.md#delta)覆盖两个 MCP 进程、C 客户端和独立守护进程。超额和截断的观察不参与下轮比较。
- [x] [只看控件和同名提示](validation/PEER_UPDATES_20261229.md#labels)通过自建输入框计数和同名按钮变化检查。
- [x] [操作后回读和派发凭据](validation/PEER_UPDATES_20261229.md#after)覆盖改名、原值不重写、实际派发后超时、界面扩展超额和不重试。
- [x] [预期文本核对](validation/PEER_UPDATES_20261229.md#check)覆盖中英文、空字符串、组合字符、读回回退、不可读值、普通及命名会话和自建安全控件。
- [x] [应用菜单精确匹配](validation/PEER_UPDATES_20261229.md#menu)覆盖省略号、空路径、重复标题、禁用项、只读查询、双向勾选回读和派发后超时。
- [x] [快捷键预检](validation/PEER_UPDATES_20261229.md#shortcut)区分缺失与零修饰键、普通与 Shift 组合、后一子菜单重复绑定，以及命中后才遇到预算不足。
- [x] [升级结果与缓存](validation/PEER_UPDATES_20261229.md#upgrade)覆盖本地模拟发布、旧缓存保护、重复启动、日志被替换和 12 种语言。未执行真实安装。
- [x] [等待差量变化](validation/PEER_UPDATES_20261229.md#wait)覆盖异步改字、采样上限、隐藏字段、读取不全、切窗和短命令截止时间。
- [x] [窗口 OCR 短语查询](validation/PEER_UPDATES_20261229.md#ocr)覆盖同名结果、低置信度隔断、快速语言检查和共享进程。保留独立进程争用失败记录。
- [x] [MCP 结构化结果](validation/PEER_UPDATES_20261229.md#mcp)覆盖三版协议、无初始化兼容、旧式版本协商、两代官方客户端和单独命名的专注会话。
- [x] [开发构建标识](validation/PEER_UPDATES_20261229.md#build)区分开发包与已发布的 RC3，核对本地包及不同版本的守护进程。
- [x] [Codex 注册](validation/PEER_UPDATES_20261229.md#registration)覆盖已禁用条目、保留注释、并发写入和保存回读，临时用户目录验证，不写真实配置。
- [x] [MCP 强制共享](validation/PEER_UPDATES_20261229.md#strict)验证服务缺失、错版、拒绝重放和批量中止。不同进程混用截图的超时仍有独立复现。
- [x] [紧凑摘要标签](validation/PEER_UPDATES_20261229.md#quoted)覆盖空白标签、控制符、多语言与同一控件的增量重建。
- [x] [MCP 参数范围](validation/PEER_UPDATES_20261229.md#schema)同步零基行号、分页和滚动上限，两代客户端验证声明，原生表格验证拒绝时选择不变。
- [x] [本地慢连接隔离](validation/PEER_UPDATES_20261229.md#peers)验证接收、回复、命令串行、过期请求和停止前的回复完整性。
- [ ] Intel 硬件和最低系统另行验证。

## 当前最新正式版（2026-12-24 · `v1.1.0`）

- **`v1.1.0`**（最新稳定版）：第 5 档速度 `hyper`（超瞬，12 语菜单栏）、常驻实时帧流 `xyzlcu stream`、AX 校验点击 `checked-click`、`xyzlcu live` 实时桥接、`plan` / `--lane` / `locate` / 后台 `drag`·`stroke`，MCP 工具增至 44 个，并修复 12 份 README 语言栏。
- **`v1.0.1`**：全新 `XYZLCU.app` 就绪检查界面、12 国语言彻底本地化（含完整阿拉伯语 RTL 与菜单栏即时切换）、`xyzlcu doctor --mcp` 根因修复，以及重构后的 12 国语言 README 与文档。
- **`v1.0.0`**：已正式将 0.15.1 / 0.15.2 / 0.15.3 开发线合并升级为稳定版。

## 历史接续检查点（2026-12-24）

- 0.15.3-dev.1（开发中，未发布）：突破升级已写入源码——完整后台按键/点击/滚动与可选最小化恢复、本机 Vision OCR、可选 DOM 桥、Agent 菜单栏安全开关、统一 mobile 命令。Linux 策略测试通过。macOS 实机验收仍 OPEN。见[突破升级](BREAKTHROUGH_UPGRADE_0.15.3.md)。已发布 0.15.0 标签与资产不变。

## 当前接续检查点（2026-12-23）

- 0.15.2-dev.1（开发中，未发布）：吸收升级已写入源码——截图隐藏覆盖层、用户接管与循环熔断、延迟基准、私有窗口截图、会话范围与混合路由。Linux 策略测试通过。macOS 实机验收仍 OPEN。见[吸收升级](ABSORBED_UPGRADE.md)与[验收说明](validation/ABSORBED_UPGRADE_0.15.2_DEV1.md)。已发布 0.15.0 标签与资产不变。

## 当前接续检查点（2026-12-20）

- 0.15.1-dev.1（开发中，未发布）：菜单栏操作中心、dry-run/guide、`#N` 复核读回、稳定本地签名脚本已写入源码。Linux 策略自检通过。macOS 界面、双击 Esc、描边像素、TCC 跨重建保留仍待 Brando 在 MacBook Pro 上验收。见[开发说明](validation/AGENT_CONTROL_CENTER_0.15.1_DEV1.md)。已发布 0.15.0 标签与资产不变。

## 当前接续检查点（2026-12-14）

- 0.15.0（2026-12-15 M4）：按用户指定数字版本发布预发行，标签 v0.15.0 对应 6b53cca；228 XCTest、110 自检、68 断言、25 传输、安装器、10 项异常包及实际解压安装通过；已发布资产重新下载校验一致。独立 Agent 与 Lab 未打包，生产安装仍保持原状，稳定版 0.14.1 不变。见[发行验收](validation/RELEASE_0.15.0_20261215.md)。继续开发须使用新版本，不复用标签。

- 开发机 M4；源码分支 dev/0.15.0-agent-identity；独立 worktree 为 ~/Developer/XYZLCU-0.15.0-agent-identity。0.14.3 生产安装未替换，main 保留原有版本基线；接手先 git fetch、核对分支与工作区，禁止重置未提交修改。
- 实现基线 863d9385757fa4611471d8d91a62172885f41b79（独立 Probe 权限引导）。M4 实际 Xcode 27.2 / Swift 6.4.2、Swift 6 语言模式、macOS 27.2.1，最低部署 macOS 13.0。v4 Probe arm64+x86_64 编译、Apple Development 严格签名和指定要求验证成功，权限策略 mock 自检退出码 0。实际产物位于 ~/Developer/XYZLCU-Agent-Probe-20261214-v4；构建日志 ~/Developer/XYZLCU-Agent-Probe-build-20261214-v4.log。
- v2 实测相同签名身份：直接执行三个 preflight 为 true，Launch Services 独立启动三个为 false；不证明真实独立 Agent TCC 授权。v4 引导新增显式 AX/录屏按钮、被动检查、输入监控仅显示状态。Swift 6 导入 C 常量错误已用最小 C 桥接修复，未关闭并发检查。
- 尚未真实点击或授予系统权限，未验证界面实拍、独立 AX、真实截图、IPC、菜单栏中心、签名升级、权限撤销后的实际派发、Intel 真机、公证和正式发行。dev.1 保持 OPEN；无真实用户授权时先完成可独立测试的 A02/A03 及 IPC 协议模型与负例，不冒用已获授权的宿主替代测试。
- 接续顺序：A02/A03 原型验收 → A04/A05 真实授权及实际能力（需要用户系统授权）→ A06/A07 IPC 与接入 → A08/A09 操作中心 → A10/A11 安全及升级回归；S01-S06 既有 P0 可独立推进；之后 C01-C10、R01-R06。仅在真实门禁通过后更新完成状态。
- 真实证据与入口：Integrations/AgentIdentityProbe/README.md、main.swift、PermissionGuide.swift、PermissionRequestBridge.h、build.sh；历史门禁见 docs/TODO.md、docs/validation/STABLE_RELEASE_READINESS_20261209.md 与 codex.md 后续章节。所有历史未完成项保留。

完整按编号汇总清单：[todolist.md](../todolist.md)。下方原清单全部保留，未通过正式验收的项不得勾选。

## 0.15.0 — 独立授权 Agent（P0，2026-12-14）

最新 A06：诊断准入、限长帧、摘要回执及一次性消费账本通过 228 项 XCTest、4 组实际独立子进程测试；生产身份认证、实际输出发布及 GUI 执行仍未完成。详见[本轮验收](validation/AGENT_IPC_RECEIPT_A06_20261215.md)及根目录 todolist.md。

**状态：独立原型和权限引导已实现、编译及模拟自检通过；真实授权、正式 Agent 接入及发行未完成。** 本节是下一版新增最高优先级的权限基础设施门禁；下方 RC9、0.14.x 历史任务与未完成门禁继续保留。

实际阻断：2026-12-14 MBP 的 XYZLCU 0.14.3 MCP check 返回 accessibility=false、screenRecording=false、inputMonitoring=false，responsibleProcess 为 tunnel-client 0.0.22；最近一次 contention=false，说明输入竞争会变化，不能与权限拒绝混为一谈。目标是减少宿主更新、路径和运行身份变化导致的重复授权，不承诺 macOS 永久保留授权。

- [ ] P0-A：核查现有 C Client、Swift Core、daemon、MCP 和签名/权限归属；设计独立签名的 XYZLCU.app，确定稳定 Bundle ID、Team ID、指定签名要求、安装路径和用户 GUI 会话生命周期。
- [ ] P0-B：Tunnel Client 仅作为通信层；GUI/AX/截图能力通过受控本地 IPC 交给 Agent。验证实际 TCC 授权主体、CLI/MCP/Agent 版本与连接身份；不把进程存活当作授权。
- [ ] P0-C：提供中英文首次启动授权引导和实时诊断：辅助功能用于 AX 操作、屏幕录制用于截图、输入监控仅按功能需要申请。只读检查不得触发授权请求；授权由用户通过系统正常流程完成，撤销或拒绝立即限制相应能力。
- [ ] P0-D：新增菜单栏状态与操作中心，显示当前代理/会话、目标应用与窗口、操作类型、范围、进度、结果与不确定状态；提供允许、拒绝、停止后续派发、人工接管及明确范围的会话信任。不得承诺已派发动作可撤销或强制取消。
- [ ] P0-E：本地 IPC 双向身份与协议版本验证、最小权限、明确授权范围、独立会话及窗口所有权、超时和不确定回执、敏感信息脱敏与有限日志；保留现有调度锁、AX 优先、目标验证、禁止自动重放和无授权时的拒绝语义。
- [ ] P0-F：实际验证宿主更新、Agent 原地签名升级、CLI/Core 更新、退出重开、重新登录/重启、睡眠恢复、权限撤销、旧版兼容及回滚。分别记录授权主体和实测权限；不修改 TCC 数据库、不关闭 SIP、不转移其他进程的授权、不默认全局 HID。
- [ ] P0-G：在自有 AppKit/WebKit fixture 验证授权后后台读写、截图、文本回读、跨窗口/多代理隔离、拒绝路径、人工接管；在用户移动鼠标/键盘时检查目标和前台保护。分别验证真实 AX 与屏幕权限，不将授权跳过记为通过。
- [ ] P0-H：保留 macOS 13+、Swift 6、C/Swift 双程序兼容入口；Agent 独立签名打包，Apple Silicon/Intel 通用构建，最低系统与 Intel 真机验收、安装/升级/回滚及 Developer ID 公证门禁。实际验证稳定身份与宿主升级解耦后才发布 0.15.0。

执行设计、入口与验收矩阵见 [codex.md 的 0.15.0 P0 交接](../codex.md#0150--独立授权-agent-执行交接p0)。不自动升级生产安装，不修改 XYZShare 或生产网页代替 fixture 验收。已有 Safari Lab、原生多行写入及调度未完成项继续独立跟踪。

### dev.1 实际进展（2026-12-14，隔离开发分支）

独立只读签名原型位于 [AgentIdentityProbe](../Integrations/AgentIdentityProbe/README.md)。M4 Swift 6 双架构、Apple Development 严格签名及指定要求验证通过。直接执行权限三项为 true，Launch Services 独立 App 三项为 false，签名身份一致；这不证明独立 App 已获授权。无系统权限修改、无生产安装、无 IPC、无 GUI 派发。现有 Core 截图正向缓存 30 秒应在后续真实 Agent 权限撤销门禁单独评估。dev.1 保持 OPEN：下一步由用户明确授权独立 App，验证同一进程实际 AX 和截图能力；再做宿主更新及 Agent 升级对比。

## 当前主线与下一版优先级（2026-12-09）

Codex 可直接接手的分阶段执行方案、入口文件和回归命令见 [codex.md](../codex.md)。本页保留验收清单。

- [x] 四机源码进展归并到 main：M6-2 UI、M6-1 单调截止及诊断、M4 AX 与 Lab 回执；MBP 历史分支已包含。保留历史提交，不强制删除各设备工作区。
- [x] RC9 预发行、通用包、SHA-256、实际解压隔离安装、重新下载校验；正式稳定版仍为 0.14.1。实际发行标签对应提交 b880300，发布状态见[整合验收](validation/UNIFIED_RC9_20261209.md)。
- [x] RC9 最终 XCTest 192/192、调度 38/38、核心自检 110/110、传输 25/25、Lab 74/74 UI；均为本次已执行范围。
- [ ] P0：Lab 0.1.10 使用现有开发签名独立构建，核对实际 Safari 原生版本与浏览器身份；仅在明确授权的本地夹具验证，不改变生产网页或扩展权限。
- [ ] P0：新 UUID 的隐藏标签页一次写入、原始目标精确 DOM、可见对照页不变、匹配终态日志、独立 verifyText；可选原生回执镜像需另行授权并验证实际发布/查询。不能把历史回执视为当前绑定，不自动重绑或重放。
- [ ] P0：原生 AXValue 与 AXSelectedText 多行失败的独立根因研究。RC9 仍分别为 5 通过/1 跳过/1 失败、6 通过/0 跳过/1 失败；禁止全局输入回退掩盖失败。
- [ ] P1：补齐 RC9 被遮挡而跳过的描边几何与像素验收；深浅色、高对比度、减少动态效果及实际 Safari 新版弹窗检查。
- [ ] P1：真实 ColumnView 文件面板、正式路径 launchd AX、数小时混合负载、最低系统兼容及 Intel 真机运行；评估 Developer ID 签名与公证。
- [ ] P1：按照已有正式发行门禁核对全部适用证据后，再生成唯一的新正式标签和发行包。预发行完整性校验不能代替功能验收。

下一版不得把独立实验模块混入默认 CLI 安装包或宣称未经验证的生产网站兼容性。执行者先读 AGENTS.md、[RC9 发行说明](RELEASE_NOTES_0.14.2_RC9.md)、[整合验收](validation/UNIFIED_RC9_20261209.md) 和独立 Lab README；历史清单中的未完成项不因本次发布自动关闭。

## 已有回归检查

这些脚本随源码提供。请在安装了 macOS 开发工具和 Python 3 的 Mac 上，从源码根目录运行 `./build.sh`。第一项可以单独运行；后四项需要已登录的图形会话，脚本会创建专用测试窗口。

| 要检查的行为 | 执行方式 |
| --- | --- |
| 输入路由、锁定策略、CLI 和 MCP 参数 | `./scripts/selftest.sh` |
| 后台写入指定窗口、切换目标、跑边启动失败时保留绑定 | `python3 -B scripts/identity_integration_test.py build/xyzlcu-core --focus` |
| 读取期间切换窗口时识别已经过期的控件引用 | `python3 -B scripts/identity_integration_test.py build/xyzlcu-core --focus-reads` |
| 按应用或进程筛选窗口，在已有授权下截图或操作控件 | `python3 -B scripts/identity_integration_test.py build/xyzlcu-core --lock-capture` |
| 截图导出失败后重试，比较上一次成功的画面 | `python3 -B scripts/identity_integration_test.py build/xyzlcu-core --diff-retry` |

只检查授权时，请使用遇到问题的入口。在终端运行 `xyzlcu check --permission accessibility`（读写控件）或 `xyzlcu check --permission screen-recording`（截图）。MCP 客户端可调用 `check`，传入 `{"permission":"accessibility"}` 或 `{"permission":"screen-recording"}`。这些命令只读取当前授权状态。

图形测试结束会打印通过、跳过、失败的数量及本机报告位置。若看到 `SKIP`，请记录跳过原因。若看到 `FAIL`，请提供失败的检查名、预期和实际结果，以及 macOS 版本和调用入口。报告可能包含本机路径和进程信息，提交问题时只摘录已去除个人信息的相关行。[问题模板](../.github/ISSUE_TEMPLATE/bug_report.md)

## 待覆盖的兼容性场景

- 在不同系统版本上验证窗口遮挡、移出屏幕、最小化、切换桌面和恢复后的行为。分别记录旧版单帧捕获和新版截图接口的结果。
- 在原生、WebKit 和 Chromium 控件上复查单击、双击、按键提交、滚动和文本选区。记录实际控件值，区分已派发操作和已验证结果。
- 在两个同进程窗口上复查延迟操作。目标关闭、替换或失去关联时，应记录拒绝结果及另一窗口的状态。
- 验证处于休眠或节能状态的后台应用，以及耗时控件响应遇到用户切换前台的情形。前后两次指针或前台快照只能证明各自采样时的状态。
- 为更多 MCP 客户端整理接入示例，分别说明启动方式、会话重连和 macOS 授权归属。使用临时文稿和示例配置。

## 待开发：交互兼容性与操作节奏

### 真人交互兼容性（P1，规划中）

目标：在用户授权的应用和测试环境中，让点按交互符合正常界面响应节奏，减少过快重复点按、事件丢失、误触及触发应用速率限制的情况。与多智能体调度器配合，保留原有专注窗口、AX 优先及安全派发策略。

- [ ] 点按生命周期：保证按下与释放成对，正确处理单击、双击及长按，使用系统交互设置和控件反馈。
- [ ] 响应感知节奏：等待目标控件就绪及操作结果确认，按应用设置操作间隔、频率上限和并发限制，避免无条件连续派发。
- [ ] 人工接管：识别明确的操作拒绝、速率限制、验证码或其他自动化限制时停止后续动作，报告原因并请求用户接管；不自动绕过限制。
- [ ] 保留安全边界：不因模拟交互而降级窗口归属验证、前台保护、命令截止时间、写事务锁及不确定结果禁止重放的约束；不默认切换为全局 HID。
- [ ] 验收：在自有 AppKit fixture 和经授权的应用测试正常单击、双击、长按、快速连续输入、慢响应、任务取消、限制触发与人工接管，记录事件数量、目标实际效果、按键释放及会话隔离。

本项属于交互体验与兼容性优化，不承诺规避反自动化检测、验证码、封禁或应用访问限制。待调度基础稳定后独立评估实现；当前仅登记 TODO，尚未开发或测试。

## 0.14.0 调度开发路线

| 版本 | 内容 | 状态 |
| --- | --- | --- |
| dev.9 | 独立命名会话批次调度、应用级顺序与跨应用并行、准入锁 | 基础已实现，Debug 专项通过 |
| dev.10 | 优先级、依赖图与任务队列 | 批内基础已实现，Debug 专项通过 |
| dev.11 | 并发资源动态分配 | 批内自适应准入已实现，Debug 专项通过；系统内存压力实机待验收 |
| dev.12 | 任务监控、恢复及持久化记录 | 批次元数据记录、状态查询与显式中断恢复已实现；常驻调度与自动监控仍待开发 |
| rc.1 | 综合压力测试、Release 与发行验收 | 已完成本次发行范围的分阶段验收；仍有明确跳过及未验证环境 |
| 0.14.0 | 正式发行（dev.1～12 已实现范围） | 发行构建及验收通过；实际发行与安装以 GitHub Release 和本机版本为准 |

详见[调度基础验收](validation/SCHEDULER_FOUNDATION.md)。真人交互兼容性保留为单独 P1 待开发项，不改变本轮调度范围。

调度依赖及优先级验收：[SCHEDULER_DAG.md](validation/SCHEDULER_DAG.md)。常驻队列、持久化与跨批次任务恢复仍待开发。

自适应准入验收：[ADAPTIVE_SCHEDULER.md](validation/ADAPTIVE_SCHEDULER.md)。资源感知非操作系统硬配额；常驻监控、持久化与恢复仍待开发。

批次历史和中断恢复验收：[SCHEDULER_JOURNAL.md](validation/SCHEDULER_JOURNAL.md)。状态查询为记录快照；不自动续跑或重放。历史容量管理、断电耐久性、常驻调度及长期压力测试待独立评估。

后续版本保留常驻任务中心、响应感知交互节奏与人工接管、历史生命周期、系统级压力事件、长时间运行及 Intel 真机/公证验收。本次不将未实现功能标记为完成。

## 0.14.1 后续开发

- [x] dev.1：只读批次状态流与进程启动身份诊断，旧记录兼容；[验收报告](validation/SCHEDULER_MONITOR.md)。
- [x] 本地显式任务服务、内存跨批次队列、历史归档基础与安全的派发前取消。
- [ ] 经授权环境的交互可靠性与人工接管；不得绕过平台限制。
- [x] 0.14.1 本次发行范围综合验收。实际发布及安装状态以 GitHub 和本机版本为准。

- [x] dev.2：批次派发前取消、显式历史归档、归档记录查询及新版去重；[验收报告](validation/SCHEDULER_CANCEL_ARCHIVE.md)。归档上限及旧版迁移仍待完善，不自动删除。

- [x] dev.3：显式本地 schedule-serve、跨批次 FIFO、容量限制和提交时绑定固定；[验收报告](validation/SCHEDULER_STREAM.md)。
- [ ] 后续：独立服务生命周期与多客户端连接、待执行队列控制、迁移/升级策略及长期压力；当前不是系统常驻服务，队列未持久化。

- [x] dev.4：本地多客户端独立 Socket 服务，状态、提交、停止及队列背压。
- [x] dev.5 基础：已验证 AX 文本写入后的确定性间隔、停止等待批次与人工接管；未新增点按模拟或绕过限制。
- [x] rc.1：通用 Release、22 组 GUI、50 会话压力、实际旧版升级与回滚；[发行验收](validation/RELEASE_0.14.1.md)。
- [ ] 后续：系统服务注册、持久队列、一般控件点击生命周期与更多交互验收、跨版本完整迁移、长时资源压力及 Intel 真机/公证。

## 0.14.2 开发

- [x] dev.1：暂停/恢复、等待批次精确取消及状态查询；默认安装与回滚调度互斥。
- [x] dev.1：私有路径下真实 launchd 测试任务注册、显式启动、Socket 身份核对、无 AX 权限拒绝、正常停止及卸载。
- [ ] 正式安装路径的 launchd Accessibility 授权及原生操作验收；当前未注册生产服务。
- [ ] 持久化跨批次队列、完整迁移、更多控件交互、长期压力、Release 及正式升级。

[本轮验收记录](validation/SCHEDULER_LIFECYCLE.md)。

- [x] dev.2/3 基础：显式元数据检查点、原计划重新接入、FIFO 恢复及降级保护；[验收](validation/SCHEDULER_CHECKPOINT.md)。
- [x] rc.1 通用候选构建、22 组 GUI、50 会话压力和隔离实际升级/回滚。
- [ ] 完整持久任务载荷与反向迁移、launchd 实际 AX 授权及操作、长期 soak、正式发行安装仍待完成。[候选验收](validation/RELEASE_0.14.2_RC1.md)。

- [x] rc.2：保留等待队列停机、迁移前离线审计与备份、运行时 AX 准入、连接内存优化；159 单元、37 调度专项和 60 秒连接测试通过。
- [ ] rc.2 后续：正式路径后台 AX 验收、完整任务载荷与反向迁移、数小时 soak 及完整 GUI 回归；[RC2 报告](validation/RELEASE_0.14.2_RC2.md)。

- [x] rc.3：信号停机保留检查点、独立备份验真、22 组 Release GUI 回归、50 会话压力及 120 秒状态连接耐久；[报告](validation/RELEASE_0.14.2_RC3.md)。
- [ ] 正式安装路径 launchd AX 授权和实际操作、完整载荷及反向迁移、数小时混合任务耐久、正式发行与安装。

- [x] rc.4 基础：真实混合任务耐久和后台 AX 专项验收工具，60 秒 240 AX 任务 Debug 通过；逐批释放池与失败元数据诊断。
- [ ] rc.4：正式 Release 重建、后台 AX 授权及实际操作、长时间混合耐久和偶发读取失败根因；[实际报告](validation/RELEASE_0.14.2_RC4_MIXED.md)。

- [x] rc.4：通用 Release 构建、120 秒 400 AX 任务、调度和协议专项、隔离升级回滚；[报告](validation/RELEASE_0.14.2_RC4.md)。
- [ ] 后台授权及真实 Release AX、数小时混合任务、全量 RC4 GUI、正式安装仍待验收。
