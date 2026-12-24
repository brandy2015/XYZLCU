# XYZLCU — Codex 下一版本开发交接

基线日期：2026-12-09。以仓库 main 的实际最新提交为准；本文记录接手时的已验证基线与尚未完成的任务，不是新版本发布声明。

## 当前接续检查点（2026-12-24）

- 0.15.3-dev.1 突破升级：完整后台 `key`/`click`/`scroll` 与可选 `--unminimize-restore`、本机 Vision OCR、可选 DOM 桥、Agent 菜单栏 Guide/范围/接管/延迟控制、统一 `mobile` 命令。未发布。Linux 策略测试通过。macOS AX/Vision/CDP/菜单栏/模拟器仍待实机验收。见 `docs/BREAKTHROUGH_UPGRADE_0.15.3.md`。

## 当前接续检查点（2026-12-23）

- 0.15.2-dev.1 吸收升级：覆盖层默认对截图隐藏、鼠标接管/双 Esc/循环熔断、六段延迟 `bench`/`replay --timing`、`screenshot --private`、可选 `session-scope`、混合路由策略。未发布。Linux 策略测试通过。macOS 覆盖层像素、Esc 监听与私有截图仍待实机验收。见 `docs/ABSORBED_UPGRADE.md` 与 `docs/validation/ABSORBED_UPGRADE_0.15.2_DEV1.md`。

## 当前接续检查点（2026-12-20）

- 0.15.1-dev.1 开发增量：独立签名菜单栏 Agent 操作中心、dry-run/guide、统一 `#N` → 动作 → 读回、首次启动 `doctor --mcp` 就绪界面、稳定本地签名脚本。未发布，不复用 v0.15.0。Linux 无法运行 AppKit/AX；策略自检通过。macOS 验收命令见 `docs/validation/AGENT_CONTROL_CENTER_0.15.1_DEV1.md`。A08/A09 真实界面与权限门禁仍 OPEN。

## 当前接续检查点（2026-12-14）

- 0.15.0（2026-12-15 M4）：按用户指定数字版本发布预发行，标签 v0.15.0 对应 6b53cca；228 XCTest、110 自检、68 断言、25 传输、安装器、10 项异常包及实际解压安装通过；已发布资产重新下载校验一致。独立 Agent 与 Lab 未打包，生产安装仍保持原状，稳定版 0.14.1 不变。见[发行验收](docs/validation/RELEASE_0.15.0_20261215.md)。继续开发须使用新版本，不复用标签。

- A06 回执增量（2026-12-15 M4）：单请求一次性回执消费账本已实现，228 项 XCTest（新增 8 项）、Swift 6 双架构类型检查、4 组真实独立子进程 socketpair 测试通过；身份为测试注入，实际系统认证及生产输出发布仍待完成。见[专项证据](docs/validation/AGENT_IPC_RECEIPT_A06_20261215.md)。

- A06 传输增量（2026-12-15 M4）：已实现 4 KiB 限长帧、非阻塞本地字节流、单调超时及精确请求摘要回执；真实 socketpair 专项 10 项、累计 XCTest 220 项通过，Swift 6 双架构类型检查通过。测试使用注入身份，真实跨进程认证与一次性响应发布待完成；未接入生产链路。见[验收报告](docs/validation/AGENT_IPC_TRANSPORT_A06_20261215.md)。

- A06（2026-12-14 M4）：已实现独立 IPC 诊断请求准入模型，严格协议、双方连接身份绑定、范围、时限、撤销、断连及防重放；210 项 XCTest（新增 12 项）通过，新增模块 Swift 6 双架构类型检查通过。尚无真实监听、传输、系统对端认证或 GUI 派发。见[专项证据](docs/validation/AGENT_IPC_ADMISSION_A06_20261214.md)。

- A05（2026-12-14 M4）：Core/Client 0.15.0-dev.1 已移除录屏权限正向缓存，新增实时采样、请求失效代次、旧帧/差分清理及采集与输出前后门禁；198 项 XCTest（新增 6 项）、110 自检、68 断言、25 传输及双架构构建通过。真实系统撤销与独立 Agent 授权仍待验收，未升级生产安装。见[实际验收](docs/validation/CORE_CAPTURE_PERMISSION_A05_20261214.md)。

- A02/A03 v5（2026-12-14 M4）：最新源码已重新编译并使用原开发证书签名，指定要求与 v4 一致；15 PASS / 0 SKIP / 0 FAIL（新签名 App 14 项、离屏源码组件 1 项）。直接/Launch Services 预检仍不同；真实授权、可见界面及 A04/IPC 未验收。详见[本轮证据](docs/validation/AGENT_PROBE_V5_20261214.md)。

- A02/A03 增量（M4 独立 QA 分支，c7a1079）：无障碍按钮/状态标签可区分；新增可重复验收脚本，实测 15 PASS / 0 SKIP / 0 FAIL（既有签名 v4 为 14 项 + 新源码离屏 AppKit 组件 1 项）。直接与 Launch Services 预检不同；未授予任何权限。新源码签名后复测、可见界面与真实授予仍未完成。见[证据与复跑](docs/validation/AGENT_PROBE_A03_20261214.md)。

- 开发机 M4；源码分支 dev/0.15.0-agent-identity；独立 worktree 为 ~/Developer/XYZLCU-0.15.0-agent-identity。0.14.3 生产安装未替换，main 保留原有版本基线；接手先 git fetch、核对分支与工作区，禁止重置未提交修改。
- 实现基线 863d9385757fa4611471d8d91a62172885f41b79（独立 Probe 权限引导）。M4 实际 Xcode 27.2 / Swift 6.4.2、Swift 6 语言模式、macOS 27.2.1，最低部署 macOS 13.0。v4 Probe arm64+x86_64 编译、Apple Development 严格签名和指定要求验证成功，权限策略 mock 自检退出码 0。实际产物位于 ~/Developer/XYZLCU-Agent-Probe-20261214-v4；构建日志 ~/Developer/XYZLCU-Agent-Probe-build-20261214-v4.log。
- v2 实测相同签名身份：直接执行三个 preflight 为 true，Launch Services 独立启动三个为 false；不证明真实独立 Agent TCC 授权。v4 引导新增显式 AX/录屏按钮、被动检查、输入监控仅显示状态。Swift 6 导入 C 常量错误已用最小 C 桥接修复，未关闭并发检查。
- 尚未真实点击或授予系统权限，未验证界面实拍、独立 AX、真实截图、IPC、菜单栏中心、签名升级、权限撤销后的实际派发、Intel 真机、公证和正式发行。dev.1 保持 OPEN；无真实用户授权时先完成可独立测试的 A02/A03 及 IPC 协议模型与负例，不冒用已获授权的宿主替代测试。
- 接续顺序：A02/A03 原型验收 → A04/A05 真实授权及实际能力（需要用户系统授权）→ A06/A07 IPC 与接入 → A08/A09 操作中心 → A10/A11 安全及升级回归；S01-S06 既有 P0 可独立推进；之后 C01-C10、R01-R06。仅在真实门禁通过后更新完成状态。
- 真实证据与入口：Integrations/AgentIdentityProbe/README.md、main.swift、PermissionGuide.swift、PermissionRequestBridge.h、build.sh；历史门禁见 docs/TODO.md、docs/validation/STABLE_RELEASE_READINESS_20261209.md 与 codex.md 后续章节。所有历史未完成项保留。

## 未完成事项总表（2026-12-14）

状态约定：勾选项仅表示明确范围的实际完成；以下未勾选项不得视为已实现或已通过。旧候选的测试证据不得直接继承为 0.15.0 验收。项目处于可接续的开发状态，不表示有后台开发进程持续执行。

### P0 — 独立 Agent、权限与控制链路

- [ ] A01 确定生产 Agent Bundle ID、签名身份及指定要求、安装位置、GUI 会话生命周期；原型 ID 不直接转为生产 ID。验证不同宿主、启动路径和实际 TCC 归属。
- [ ] A02 完成授权引导的实际界面验收（中文/英文、键盘与辅助功能、高对比度、深浅色、窄窗口）；验证真实系统授权请求、拒绝、部分授权、撤销、重新检查及必要时重启，输入监控默认不申请。
- [ ] A03 已有可重复原型验收脚本，待新签名版及完整界面复测：签名、双架构、直接执行和 Launch Services 报告、无效参数、报告路径保护、权限策略与真实 UI 组件测试。区分模拟测试和真实授权。
- [ ] A04 在已明确授权的独立 Agent 进程内，使用自有 AppKit/WebKit fixture 验证实际 AX 读写及截图，验证用户操作和目标窗口隔离；分别取得独立读回证据。缺权时保持 BLOCKED，不绕过系统授权。
- [ ] A05 Core 截图正向缓存已移除并通过模型/构建回归；待真实系统撤销、独立 Agent 新路径及性能验收。保留派发前实时授权、部分撤销及错误分类门禁，不让缓存或旧回执放行。
- [ ] A06 已实现诊断准入、限长帧、摘要回执、一次性消费账本及真实独立子进程通信测试；待生产跨进程连接、双方系统身份及 GUI 会话认证、实际输出发布事务、连接/请求认证、生产断连及并发背压实测。不得以模拟身份代替实际认证；不得开放未认证控制端口。
- [ ] A07 将 Tunnel Client 与 GUI 授权主体解耦，保留 C Client/Swift Core 命令契约；对 CLI/MCP/daemon/Agent 的真实路由、版本与错误回执验收，避免双派发或旧路径降级绕过。
- [ ] A08 实现菜单栏操作中心：实时显示发起者、会话、目标应用/窗口、操作类型和路径、授权范围、进度及确定/不确定结果；敏感内容默认不持久化。
- [ ] A09 实现用户允许、拒绝、人工接管、停止后续派发及可撤销的限定会话信任；验证权限范围、时限、窗口变化、撤销，明确已派发动作不可保证撤回。
- [ ] A10 保留 AX 优先、窗口所有权、应用事务锁、调度准入、前台/指针保护、单调截止时间、独立读回、未知结果不自动重放；验证多代理同窗/同 PID 竞争及跨窗口隔离。
- [ ] A11 独立授权身份稳定性回归：宿主更新、CLI/Core 更新、Agent 同身份升级及签名变化、退出重开、重连、重新登录/重启、睡眠恢复、权限撤销、兼容旧版和回滚；真实记录每次权限与动作结果，不能保证永不重新授权。

### P0 — 既有 Safari / 原生 AX 阻断（不得因新 Agent 自动关闭）

- [ ] S01 Safari Lab 0.1.10：核实安装及扩展身份，独立开发签名构建；自有回环页验证原生 UUID 回执、显式绑定、撤销和实际连接身份。
- [ ] S02 隐藏标签页完整事务：两个自有独立文档、同窗口与实例核对、新 UUID 唯一多行写入、Unicode/空行/尾换行精确一致、input/change 各一次、可见对照页不变、匹配终态回执和独立 verifyText。
- [ ] S03 回执生命周期：popup 重开、背景上下文重启、断连、超时、过期、撤销、重载、重复 UUID、日志容量/故障及晚到回执；原绑定无效时拒绝继续，不自动重绑或重放。
- [ ] S04 可选 native mirror 默认关闭；只有明确授权及签名配置确认后才做真实发布/查询验收，历史回执仅保留必要元数据。
- [ ] S05 AppKit/WebKit 独立复现 AXValue 和 AXSelectedText 多行失败，记录 AXError、可写属性、PID/窗口/控件归属、选区、独立 DOM、事件及前台/指针证据；精确 UTF-16 三次读回。
- [ ] S06 在证据支持下最小修复原生 AX 多行问题；验证只读、禁用、未知归属、过期、超时、替换控件、相同值不写入及非目标窗不变；禁止全局键鼠回退掩盖失败。

### P1 — 交互、界面、调度与兼容性

- [ ] C01 RC9 描边像素与几何（此前遮挡跳过）；原生和 Safari Lab 深浅色、高对比度、减少动态效果、窄窗及实际新版 Safari 弹窗。
- [ ] C02 真实 ColumnView 文件选择与 item-open、准确文件 URL、独立目的端验收，不以 ListView 或关闭面板替代。
- [ ] C03 窗口遮挡、移出屏幕、最小化、空间切换、恢复；单帧与新版截图路径分别验收。AppKit/WebKit/Chromium 单击、双击、滚动、按键提交及文本选区实测。
- [ ] C04 同进程多窗口、目标关闭/替换/失去关联、休眠及节能应用、慢响应与用户前台切换；记录正确拒绝及另一窗口状态。
- [ ] C05 响应感知交互节奏：成对按下/释放、单击/双击/长按、目标就绪、应用级间隔/速率/并发限制、事件丢失及结果确认。
- [ ] C06 取消、限制触发及人工接管专项：识别验证码/速率限制后停止，报告用户，不绕过；自有 fixture 检查事件计数、真实动作、按键释放及会话隔离。
- [ ] C07 正式安装路径的真实 launchd AX 授权与操作、可选常驻服务生命周期、显式启停注册及卸载、多个客户端；保留用户选择及最小权限。
- [ ] C08 调度持久队列/任务载荷、检查点、显式恢复、跨版本正向与反向迁移、兼容旧记录、归档上限及历史生命周期；不删除数据强行降级，不自动续跑/重放。
- [ ] C09 系统内存压力与自适应准入实机、资源与连接内存、长时（数小时）混合任务 soak、取消/超时/恢复、偶发读取失败根因、完整 GUI 与压力回归；记录实际 PASS/SKIP/FAIL。
- [ ] C10 更多 MCP 客户端接入示例、启动、会话重连及权限归属；生产网站兼容性须另行明确授权并验证独立保存结果，不以 XYZShare/ASC 生产任务代替 fixture。

### P1 — 发行、平台与工程交付

- [ ] R01 保持 macOS 13+、Swift 6、C/Swift 入口及已有数据/协议兼容；实际最低系统运行和 Intel 真机测试，不能用 universal 架构切片替代。
- [ ] R02 确定 Developer ID 签名、Hardened Runtime/适用 entitlement、公证、Gatekeeper 验收；验证独立 Agent 与现有 Core/Client 版本、安装路径、签名及真实安装。
- [ ] R03 实际升级与回滚、旧版并存/迁移、服务启停、故障恢复和用户数据保护；隔离验证后才允许升级正式安装。
- [ ] R04 在最终源码和实际候选二进制上全量重跑现有 unit/core/transport/GUI/scheduler/Safari Lab/installer/负例/包完整性测试；旧版本数据仅供基线参考。记录环境、版本、源码 SHA 与证据。
- [ ] R05 核对所有适用发行门禁，明确未解决缺陷和范围；同步 C/Swift 版本及敏感测试、双语 README、CHANGELOG、AGENTS、codex、TODO、候选记录和实际验收报告。
- [ ] R06 生成新唯一标签及通用发行包、摘要、manifest；发布后重新下载，验证签名、版本、SHA-256 和发行状态；不覆盖旧标签/资产，不擅自提升 Latest。0.15.0 正式发行仍待完成。

## 0.15.0 — 独立授权 Agent 执行交接（P0）

登记日期 2026-12-14；本次文档基线 main 052a532b5a0e9b85522ed6103f75f00d8480271f（0.14.3 整合发行准备）。实际 MBP 运行 0.14.3，MCP check 报告宿主 tunnel-client 0.0.22，AX/Screen Recording/Input Monitoring 均 false，最近一次 contention=false、screenLocked=false。输入竞争是独立、动态状态，不等于权限拒绝。该架构改造已有隔离原型和模拟策略自检，但生产 Agent 尚未实现、授权及发行；下方 RC9 基线和已有 P0/P1 未完成项保留历史语义。

### 目标架构与边界

    ChatGPT / Codex / MCP / CLI
              |
      Tunnel Client（通信、会话，不承担 GUI 授权）
              |
      本地受控 IPC（身份、协议、范围、回执）
              |
      XYZLCU Agent.app（稳定签名应用身份，用户 GUI 会话）
              |
      已授权的 AX / 窗口截图 / 必要输入能力

先验证 macOS 实际权限归属再决定进程拆分：固定 Bundle ID、Team ID、指定签名要求及安装路径是设计目标，不代表 TCC 一定把 Agent 识别为授权主体或升级后一定保留授权。禁止把 GUI 能力放入 root 守护进程、伪造身份、修改 TCC 数据库、关闭 SIP、自动点按系统授权、继承其他进程授权或绕过系统保护。用户明确授予、撤销和限制权限；缺权时按功能拒绝并指引正确宿主。

### 分阶段实施（正式验收门禁均未关闭）

| 阶段 | 内容 | 关闭门禁所需证据 |
| --- | --- | --- |
| dev.1 | 权限归属与签名身份原型；比较现有 daemon/CLI/MCP 与独立 Agent | 真实 check、进程及签名身份；用户正常授权后 AX 与截图各自成功 |
| dev.2 | 受控 IPC、协议协商与生命周期；保留现有 C Client/Swift Core 命令契约 | 未授权客户端、错误 UID/身份、错误协议、断连、超时、重放和旧版请求被正确处理；稳定会话绑定 |
| dev.3 | 首次授权引导、中英文权限诊断、菜单栏操作中心 | 用户看得到目标、请求范围、当前动作/结果；允许、拒绝、人工接管、停止后续派发、限定范围信任均有实际证据 |
| dev.4 | 升级、撤销、重连、后台隔离与回归 | 宿主升级与 Agent 签名升级前后分别实测；权限撤销立即生效；实际重启/睡眠恢复；无跨窗口写入和未经授权操作 |
| rc.1 | 通用发行包、独立签名、公证、兼容安装与回滚 | arm64/x86_64、macOS 13+ 最低系统、Intel 真机、真实安装/升级/回滚、签名与公证证据 |
| 0.15.0 | 正式发行 | 所有适用权限基础设施门禁通过；其余历史缺陷如实披露，未验证不宣称完成 |

### 实施入口与必须保留的约束

先读 AGENTS.md、Package.swift、build.sh、Sources/client/xyzlcu.c、Sources/xyzlcu/main.swift、Sources/xyzlcu/PermissionAccess.swift、Sources/xyzlcu/BoundedSocketIO.swift、Sources/xyzlcu/AgentSessions.swift、Sources/xyzlcu/AgentScheduler.swift 及 Sources/IdentityProof 下的 DispatchAuthority、ProtectedPolicy、AgentSessionPolicy、ScopedInputActivity、CommandDeadline。核对实际调用关系后，再决定新增 Agent target 和打包方式；不得先假定已有 Agent.app。复用 scripts/install_pair.py、scripts/install_pair_test.py、scripts/upgrade_permissions_test.py 和 scripts/identity_integration_test.py 的已验证契约，扩展专项测试，不把旧脚本的隔离安装结果当作生产 TCC 授权实测。

- 保持 C/Swift 双程序入口、macOS 13+、Swift 6 和已有命令兼容性；新 Agent 的精确 Bundle ID、签名方式、IPC 机制和启动方式在 dev.1 核实后确定。常驻或登录启动须用户显式选择，不默认注册或提权。
- IPC 优先评估可验证对端身份的本地机制；要求同账户、用户 GUI 会话、连接及请求身份认证、协议版本、有限消息大小、授权范围、过期/撤销、并发门禁。禁止公开未认证控制端口或仅凭客户端自报身份放行。
- AX 优先，权限按能力检查；截图权限与 AX 分开；输入监控非普通 AX 控制必需，默认不额外请求。check 保持被动；request 仅在明确的用户请求和合适会话中引导系统授权，不自动恢复授权。
- 菜单栏中心应记录操作发起者、会话、目标、动作类型、权限范围和真实回执；敏感文本、密码、截图、文件内容默认不进入持久日志。信任仅限用户明确选定的应用/窗口、能力及会话或时限，不允许无限制全局信任；撤销可阻止后续动作，已派发/不确定任务不得宣称撤回或自动重放。
- 保留会话/窗口所有权、应用事务锁、调度准入、作用域、截止时间、独立读回、现有前台/指针保护及不确定回执语义。输入竞争单独诊断；不关闭 Siri 等系统服务，不以伪装真人或绕过平台限制为目标。

### 专项验收矩阵

| 场景 | 验收要求 |
| --- | --- |
| 首装、拒绝、部分授权、撤销 | 正确显示真实权限主体；只拒绝需要缺失权限的能力；未授权操作不派发 |
| CLI/MCP/Tunnel 入口与版本切换 | 权限检查和实际动作由同一已验证 Agent 身份完成；宿主升级不自动要求重新授权的目标须实测，不作保证 |
| Agent 同身份升级、签名变化、重启、重新登录 | 记录 TCC 结果、实际 AX/截图行为与必要用户操作；失效明确提示，不转移/伪造权限 |
| 多代理与操作中心 | 两个窗口、同 PID 冲突、用户接管、限定信任、撤销、断连、超时；无跨范围写入、无重复派发 |
| 真实 AppKit/WebKit | 授权后后台写入、多行独立回读、文件面板、截图；非目标窗口不变；不能以 API 返回成功替代业务结果 |
| 发行 | 旧版并存/迁移、升级回滚、实际签名安装、双架构、最低系统/Intel 实测和公证；不覆盖已发布标签 |

先完成只读基线与 dev.1 身份验证，再实施 IPC 与 UI，之后回归、签名及发行。用户未授权、权限回归未验证或后台操作未验证时，不发布为已解决。完整证据写入 docs/validation，更新 TODO、codex、双语 README、CHANGELOG、AGENTS 及发行文档；仅规划变更不提升运行版本。生产 App Store Connect 和 XYZShare 仅在用户另行授权的真实业务验收阶段使用，不作为绕过授权的测试对象。

### dev.1 实际进展（2026-12-14，隔离开发分支）

独立只读签名原型位于 [AgentIdentityProbe](Integrations/AgentIdentityProbe/README.md)。M4 Swift 6 双架构、Apple Development 严格签名及指定要求验证通过。直接执行权限三项为 true，Launch Services 独立 App 三项为 false，签名身份一致；这不证明独立 App 已获授权。无系统权限修改、无生产安装、无 IPC、无 GUI 派发。现有 Core 截图正向缓存 30 秒应在后续真实 Agent 权限撤销门禁单独评估。dev.1 保持 OPEN：下一步由用户明确授权独立 App，验证同一进程实际 AX 和截图能力；再做宿主更新及 Agent 升级对比。

## 1. 接手前检查

先阅读 [AGENTS.md](AGENTS.md)、[TODO.md](docs/TODO.md)、[RC9 整合验收](docs/validation/UNIFIED_RC9_20261209.md)、[正式发行门禁](docs/validation/STABLE_RELEASE_READINESS_20261209.md)、[Safari Lab README](Integrations/SafariWebEngine/README.md) 和 [RC9 发行说明](docs/RELEASE_NOTES_0.14.2_RC9.md)。

    git status --short --branch
    git fetch origin --prune --tags
    git log -5 --oneline
    git worktree list
    python3 -B scripts/verify_candidate_baseline.py
    xcodebuild -version
    swift --version
    sw_vers

先确认当前工作区、实际工具链和运行任务；如果有未提交修改、远端新提交或活跃会话，先识别归属，不覆盖、不重置、不强制合并。以独立 worktree 进行新候选的构建和测试。独立模块可以并行验证，涉及相同源码、签名、Safari 注册或 GUI 会话的任务串行执行；统一收敛到 main，不另造长期分叉。

## 2. 当前版本与真实状态

| 模块 | 已核实状态 |
| --- | --- |
| 推荐正式稳定版 | 0.14.1；GitHub Latest |
| 最新已发布预发行 | 0.14.2-rc.9；Core/Client 双版本一致 |
| RC9 不可变发行标签对应提交 | b880300c1769ab7987ec39900a8898ec0055c790 |
| 本文编写前 main | 4ba6c1bde2504c8acc217a2d27d91640aeae3abe |
| 独立 Safari Lab | 0.1.10 / native 1.1.10；未签名构建通过，不含在 CLI ZIP |
| 部署目标 | macOS 13+；维持既有 Swift 6 和 C/Swift 双程序构建方式 |
| 原生 AX 多行 | AXValue 5 PASS / 1 SKIP / 1 FAIL；AXSelectedText 6 PASS / 0 SKIP / 1 FAIL |
| 真实 Safari 证据 | 0.1.4 可见标签页完整写入/回读通过；隐藏页实际 DOM 写入与对照页隔离通过，但回执丢失、独立 verifyText 未执行 |
| RC9 GUI | Focus 18 PASS / 1 SKIP / 0 FAIL，描边像素验收因遮挡跳过 |

RC9 安装包：[Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.9) · [ZIP](https://github.com/brandy2015/XYZLCU/releases/download/v0.14.2-rc.9/xyzlcu-v0.14.2-rc.9-macos-universal.zip) · [SHA256SUMS](https://github.com/brandy2015/XYZLCU/releases/download/v0.14.2-rc.9/SHA256SUMS)。

RC9 发行包已重新下载校验，192/192 XCTest、110/110 自检、25/25 传输、38/38 调度、74/74 独立 Lab UI 等通过。不得将旧证据当作新代码的实际测试结果。

## 3. P0 — 先解决功能阻断

### P0-1：Lab 0.1.10 开发签名与真实 Safari 通信

- [ ] 核查实际已安装扩展、现有开发签名身份、目标机器及系统版本，确认使用准确的宿主和扩展版本。
- [ ] 在独立构建目录按 Lab README 生成开发签名构建，严格校验签名、资源、版本和默认权限。
- [ ] 在用户正常授权的自有回环测试页，验证扩展身份、实际原生通信 UUID 回执、显式文档绑定和撤销。
- [ ] 记录浏览器端 UUID 与宿主端请求的一致性、连接或上下文丢失的实测结果。端口对象和原生 callback 不等于送达或 DOM 成功。

入口：Integrations/SafariWebEngine/build-lab.sh、lab-version.py、Native/AppDelegate.swift、Native/SafariDeliveryPolicy.swift、Native/SafariWebExtensionHandler.swift、Extension/background.js、Extension/popup.js。

验收：真实签名构建与实际浏览器身份匹配；明确关联的原生探针回执；绑定准确、可撤销；不自动启用扩展，不强制选举旧注册，不扩大网站权限。

### P0-2：隐藏标签页事务、回执日志与独立读回

- [ ] 使用现有 live-pair-fixture.py 创建两个独立自有文档；确认目标 hidden、对照 visible、相同原生窗口、文档实例及初始状态。
- [ ] 按当前协议使用新 UUID 只派发一次合成多行 replaceText；目标文本须精确保留 Unicode、空行和尾部换行，input/change 各一次，对照页不变。
- [ ] 在 popup 重开、后台上下文重启或原生连接断开等场景，验证已提交终态回执按原请求 UUID 查询，区分历史事实与当前操作权限。
- [ ] 在仍合法有效的绑定下执行独立新 UUID 的 verifyText；若绑定丢失，停止原事务并记录未完成的独立验证，不恢复过期权限，不重放写入。
- [ ] 可选 native mirror 保持默认关闭。只有另行批准其能力及签名配置后才执行真实镜像发布和查询验收；不得保存文本、URL、文档令牌或队列命令到历史回执。
- [ ] 覆盖断开、超时、过期、撤销、重载、重复 UUID、日志容量/失败、晚到回执；不确定结果保留为不确定。

入口：Extension/background.js、Extension/protocol.js、Extension/content.js、Extension/receipt-journal.js、Native/LabNativeRequest.swift、Tests/live-pair-fixture.py、Tests/binding-lifecycle.test.cjs、Tests/receipt-journal.test.cjs、Tests/native-receipt-mirror-checks.py。

验收：两个页面的独立证据、唯一写入、匹配终态回执、独立读取全部通过；连接失效后无恢复旧授权或重复派发。若任一条件缺失，保持该门禁 OPEN。

### P0-3：原生 AXValue / AXSelectedText 多行写入根因

- [ ] 在自有 AppKit 和 WebKit 夹具分别复现 RC9 的两条失败路径，记录真实 AXError 域和值、属性是否可写、控件/窗口/PID 归属、选区、独立 DOM 值、事件计数和前台/指针采样。
- [ ] 保留精确 UTF-16 三次稳定读回、相同值不写入、截止时间及窗口隔离；区分 provider 拒绝与未知结果。
- [ ] 在证据支持时做最小修复；不能修复的平台限制须记录，并继续评估独立扩展方案，不以全局键鼠回退掩盖失败。
- [ ] 对只读、禁用、未知归属、超时、控件替换等反例回归；禁止不确定写入自动重试。

入口：Sources/xyzlcu/NamedAXSelectionReplace.swift、Sources/xyzlcu/main.swift、Sources/xyzlcu/ScopedAXTransaction.swift、Sources/IdentityProof/AXTextReadback.swift、scripts/identity_integration_test.py。

验收：两条独立真实 WebKit 多行测试分别通过；实际 DOM 与预期完全一致，事件证据符合协议，不改变非目标窗口，不产生全局输入事件。不能仅凭 AX 返回成功关闭门禁。

## 4. P1 — 体验、兼容性及正式发行

| 顺序 | 开发重点 | 完成条件 |
| --- | --- | --- |
| P1-1 | UI / 无障碍 | 保留 RC8 描边与 Lab 双语布局；补齐 RC9 遮挡跳过的实际描边像素/几何测试，检查深浅色、窄窗口、高对比度、减少动效和新版真实 Safari 弹窗 |
| P1-2 | ColumnView 文件面板 | 自有 fixture 的实际分栏选择、精确文件 URL、独立目标结果；面板关闭本身不算成功 |
| P1-3 | 调度与后台服务 | 正式路径经授权的 launchd AX、真实混合负载长时测试、取消/超时/恢复、无跨会话错误写入、资源与检查点稳定性 |
| P1-4 | 安装与平台 | macOS 13 最低系统验收、Intel 真机运行、Developer ID/公证评估；隔离安装、升级、回滚和兼容性检查 |
| P1-5 | 正式发行 | 逐项关闭适用正式门禁，生成新唯一版本与标签，验证双架构包、签名、摘要、实际解压安装、发布后重新下载 |

生产 App Store Connect、官网保存和其他网站兼容性属于后续独立验收范围，需明确网站授权与可控测试材料。当前不得修改 XYZShare、审核资料或生产网页来替代测试。

## 5. 回归执行清单

从本次新候选的独立源码目录执行；测试结果应记录机器、实际系统、版本、源码 SHA、PASS/SKIP/FAIL 和证据路径。

    swift test --jobs 4
    ./build.sh
    bash scripts/selftest.sh "$PWD/build/xyzlcu-core"
    python3 -B scripts/transport_deadline_test.py "$PWD/build/xyzlcu-core" "$PWD/build/xyzlcu"
    python3 -B scripts/install_pair_test.py

逐个执行以下真实 GUI 专项，使用自有窗口和独立会话，不同时争夺同一目标：

    for suite in focus named-ax-text press-capability bounded-press-search bounded-deep-search scheduler background-ax-value background-text; do
      python3 -B scripts/identity_integration_test.py "$PWD/build/xyzlcu-core" "--$suite" || break
    done

已知两条多行专项可能失败；应分别记录失败而不是把它们计为通过。其余文件面板、launchd 与长时负载专项先查看仓库现有脚本的帮助和适用门禁，再运行。

    L=Integrations/SafariWebEngine
    node "$L/Tests/background-routing.test.cjs"
    node "$L/Tests/binding-lifecycle.test.cjs"
    node "$L/Tests/receipt-journal.test.cjs"
    python3 -B "$L/Tests/native-request-contract-checks.py"
    python3 -B "$L/Tests/native-receipt-mirror-checks.py"
    python3 -B "$L/Tests/receipt-mirror-config-checks.py"
    python3 -B "$L/Tests/run-receipt-journal-fixture.py"
    python3 -B "$L/Tests/run-webkit-fixture.py"
    python3 -B "$L/Tests/live-pair-fixture.py" --selftest

签名构建、双页 before/after、Swift 6 state/delivery policy 和真实打包 WebKit UI 的完整执行步骤，以 Lab README、RC9 整合验收和 UI_REFRESH_20261209.md 为准。合成测试通过不等于真实 Safari 通过。

## 6. 版本、交付与 Git 规则

- 每一阶段先检查实际现状，再修改相关源码；保持现有命名、架构、最低系统和安全边界。不同机器上的同一模块变更通过明确分支和测试证据合并。
- 不覆盖 RC9 标签或发行资产，不因只改文档而提升运行版本。新核心版本同步 C/Swift 声明和版本敏感测试；Lab 版本独立管理。
- 保留已验证 UI、专注窗口隔离、配对安装、原生请求契约、单调截止、元数据日志、无自动重放及显式恢复机制。
- 不删除现有数据或检查点来强行降级，不修改系统全局权限，不杀死活跃任务，不为通过测试而削弱验证。
- 交付时同步 README.md、README.zh-CN.md、CHANGELOG.md、AGENTS.md、codex.md、docs/TODO.md、docs/RELEASE_CANDIDATES.md、版本说明与验收报告。源码、测试、签名、安装、发布和真机验收分别列状态。
- 所有完成项须有本轮实际证据。未完成项留在清单并标明具体阻断。测试完成后释放自有会话、撤销测试绑定、停止临时服务。
- 仅在适用门禁通过后发布正式版；如仍存在已知缺陷，只能按清楚限定的范围发布预发行，稳定版 0.14.1 不自动覆盖。

## 7. Codex 接续顺序

2026-12-14 新增优先门禁：先执行本文顶部 0.15.0 独立授权 Agent dev.1（权限归属与签名身份），再按其阶段推进；下述原有接续顺序及 Safari/AX 未完成门禁继续保留。

P0-1 签名及身份 → P0-2 隐藏页回执与独立回读 → P0-3 AX 根因 → P1 UI/兼容性/耐久 → 全量回归及发行。先解决可独立验证的问题，不重复已完成的 RC9 发布工作。每个阶段更新实际证据及本文件任务状态，提交到 Git；没有充分证据的功能不得标记完成。
