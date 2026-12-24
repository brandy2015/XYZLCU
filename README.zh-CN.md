# XYZLCU

[English](README.md) · [使用手册](docs/USER_GUIDE.zh-CN.md) · [稳定版说明](docs/RELEASE_NOTES_0.14.1.md) · [RC9 更新说明](docs/RELEASE_NOTES_0.14.2_RC9.md) · [后续开发](docs/TODO.md) · [Codex 开发交接](codex.md) · [安全说明](SECURITY.md)

XYZLCU 让终端或支持 MCP 的客户端操作一个 macOS 窗口，同时你可以在别的应用里继续用鼠标。专注模式通过所选窗口的辅助功能控件读取文字、编辑、点击和滚动。可选的紫青色跑边标出当前目标。需要 macOS 13 或更高版本。

0.15.0 已发布预发行：M4 独立签名 Agent 原型和主动授权引导已编译、模拟权限策略自检通过；真实独立授权、AX/截图、IPC 和正式接入仍未完成。见[原型](Integrations/AgentIdentityProbe/README.md)、[未完成清单](todolist.md)及[交接](codex.md)，CLI/Core 预发行包用于隔离验收，不是稳定升级。

本分支的开发版 0.15.1-dev.1 增加菜单栏 Agent 操作中心、dry-run/guide 预览、紧凑 `#N` 复核与读回，以及稳定本地签名脚本。这些内容不在已发布的 0.15.0 安装包中。见 [Agent 操作中心](Integrations/AgentControlCenter/README.md) 与[开发说明](docs/validation/AGENT_CONTROL_CENTER_0.15.1_DEV1.md)。

开发版 0.15.2-dev.1 吸收了截图不可见覆盖层、用户接管保护、循环熔断、六段延迟遥测、单窗口私有截图、可选会话范围和混合路由策略。`instant` 档现为点击/按键保持 1 ms、双击间隔 3 ms、拖拽步进 0 ms。尚未发布；macOS 界面验收仍待完成。见[吸收升级说明](docs/ABSORBED_UPGRADE.md)与[验收说明](docs/validation/ABSORBED_UPGRADE_0.15.2_DEV1.md)。

开发版 0.15.3-dev.1 补齐后台 `key` / `click` / `scroll` 与可选 `--unminimize-restore`，加入本机 Apple Vision OCR、可选 Chrome/Electron/Safari DOM 桥、Agent 菜单栏的 Guide / 会话范围 / 接管 / 延迟控制，以及统一的 `xyzlcu mobile` 模拟器与 `adb` 命令。尚未发布；Linux 策略测试已通过，macOS 界面验收仍待完成。见[突破升级说明](docs/BREAKTHROUGH_UPGRADE_0.15.3.md)。

## 项目状态 · 2026-12-09

2026-12-09 更新：RC9 与独立 Lab 0.1.10 整合 M6-2、M6-1、M4 开发成果；MBP 历史提交均已包含。正式版仍推荐 0.14.1。详见[统一整合验收](docs/validation/UNIFIED_RC9_20261209.md)。

| 渠道 | 版本 | 当前状态 |
| --- | --- | --- |
| [当前预发行](https://github.com/brandy2015/XYZLCU/releases/tag/v0.15.0) | 0.15.0 | 已发布及重新下载验证，228 项 XCTest、通用 CLI/Core；不含 Agent/Lab。[验收](docs/validation/RELEASE_0.15.0_20261215.md) |
| [IPC 回执生命周期 A06](docs/validation/AGENT_IPC_RECEIPT_A06_20261215.md) | 0.15.0-dev.1，隔离进程测试 | 228 项 XCTest、4 组实际子进程通信；模拟身份，生产认证及输出发布待完成 |
| [IPC 传输 A06](docs/validation/AGENT_IPC_TRANSPORT_A06_20261215.md) | 0.15.0-dev.1，隔离传输 | 220 项 XCTest、实际 socketpair 帧传输；跨进程认证及发布待完成 |
| [IPC 准入 A06](docs/validation/AGENT_IPC_ADMISSION_A06_20261214.md) | 0.15.0-dev.1，隔离模型 | 210 项 XCTest、Swift 6 双架构类型检查通过；真实传输与系统对端认证待完成 |
| [Core 录屏撤销保护 A05](docs/validation/CORE_CAPTURE_PERMISSION_A05_20261214.md) | 0.15.0-dev.1，隔离构建 | 198 项 XCTest、110 自检、68 断言、25 传输通过；真实撤销及独立授权待验收 |
| [独立 Agent 原型 A02/A03](docs/validation/AGENT_PROBE_V5_20261214.md) | 0.15.0 dev.1 隔离验证 | 新签名 v5 的 14 项及离屏源码组件 1 项通过；真实授权及可见界面待验收 |
| main 整合基线 | 0.14.3 | 整合源码重新构建，仅版本变更；发行校验待完成 |
| M4 历史 AX 验证分支 | RC8 源码 + 未发布补丁 | 187 项 XCTest、arm64 Release 构建、Debug/Release 原生文本各 8/8、深度搜索各 9/9；两条 WebKit 多行写入仍失败；未安装 |
| M4 历史 Safari Lab 回执候选 | Lab 0.1.6 / 原生 1.1.6 | 未签名构建；路由 40/40、记录策略 9/9、自有真实 WebKit 数据库与重载 15/15、原有 WebKit 32/32、打包界面 72/72；真实 Safari 扩展生命周期待验收 |
| M4 历史 Safari Lab 绑定候选 | Lab 0.1.7 / 原生 1.1.7 | 生命周期 9/9、实际自有 WebKit 34/34、打包界面 74/74；未签名构建，未安装 |
| [正式发行](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.1) | 0.14.1 | 通用 Release 与升级专项已验收；具体范围见发行报告 |
| [历史预发行版](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.9) | 0.14.2-rc.9 | 已发布，真实重新下载校验通过；Safari 多行限制仍存在 |
| [上一预发行版](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.7) | 0.14.2-rc.7 | 历史调度检查点候选 |
| [历史预发行版](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.6) | 0.14.2-rc.6 | 2026-12-09 已发布；重新下载的通用发行包、签名和隔离安装回归已验证 |
| [历史预发行版](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.5) | 0.14.2-rc.5 | 2026-12-09 已发布；通用发行包校验值和签名已验证；Safari 多行文本验收失败 |
| [历史预发行版](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.4) | 0.14.2-rc.4 | 历史通用构建与 400 个混合 AX 任务通过；后台授权及长时验收仍待完成 |
| 独立 Safari Lab | 0.1.4 / 原生 1.1.4 | 开发签名构建；31 项路由、32 项 WebKit、8 项状态检查通过；真实授权本地可见标签页写入及回读通过；隐藏目标页写入与隔离的网页证据通过，扩展回执与独立读取待验收 |
| 独立 UI 候选 | Lab 0.1.5 / 原生 1.1.5 | 未签名构建；64 项真实 WebKit 界面检查通过；0.1.5 真实 Safari 待验收 |
| 当前独立 Lab | 0.1.10 / 原生 1.1.10 | 整合未签名构建；界面 74、路由 48、契约 43、截止控制 20 项通过；真实 Safari 待验收 |
| 平台 | macOS 13+ | arm64/x86_64 通用构建；Apple Silicon 验证；Intel 真机未验收 |

2026-12-09 M4 本地 AX 验证：区分 PID 读取失败、不同进程和未证实的窗口归属，不放宽窗口隔离；具名文本采用精确 UTF-16 比较、相同内容不写入及有界稳定回读。原生验收通过，两条 WebKit 多行写入仍失败。详见[实际验收](docs/validation/M4_AX_VERIFICATION_20261209.md)。

2026-12-09 诊断记录（已整合 main）：rc.5 实际 Debug 编译通过，但独立自有 WebKit 夹具的 AXValue 和 AXSelectedText 多行写入均失败；RC5 不包含该问题的修复，诊断没有替换已安装版本。详见 [回归证据](docs/validation/BACKGROUND_WEB_TEXT_RC5_20261209.md)。

2026-12-09 Safari Web Engine Lab 0.1.1 候选：增加独立只读回读及延迟 DOM 回滚检测，隐藏 WebKit 27/27、路由模拟 16/16，未签名和开发签名构建通过。仍只限本地测试页，真实 Safari 消息链路及生产网页多行编辑未验收。详见 [专项验证](docs/validation/SAFARI_WEB_ENGINE_0.1.1_20261209.md)。

2026-12-09 Lab 0.1.2：原生版本 1.1.2，原路径签名重建及版本验证通过。真实 Safari 状态查询仍不稳定（3/6 成功、3/6 SFErrorDomain 1），生产网页未验收。详见 [诊断报告](docs/validation/SAFARI_WEB_ENGINE_0.1.2_20261209.md)。

2026-12-09 Lab 0.1.3：原生 1.1.3 签名重建，新增有限只读查询重试和原生版本挑战；状态策略 8/8、路由 21/21、隐藏 WebKit 27/27。真实 Safari 状态 7/12 成功、5/12 未知，旧注册及真实链路验收尚未解决。[诊断报告](docs/validation/SAFARI_WEB_ENGINE_0.1.3_20261209.md)。

2026-12-09 main 整合：诊断与 Safari Lab 分支已合并；M6-2 实测核心 175 项 XCTest、原生 Release 构建、状态策略 8/8、路由模拟 21/21、自有 WebKit 夹具 27/27 和 Lab 0.1.3 未签名构建通过。未发布或安装，真实 Safari 链路仍待验收。详见 [本次整合验收](docs/validation/MAIN_INTEGRATION_20261209.md)。

2026-12-09 RC6 源码候选：面板关闭必须有完整 AX 数组证据；单次完整选择样本校验数量与身份；确认前重新检查精确文件和启用动作。关闭面板不代表接收端已接受。177 项 XCTest、Debug/Release 原生 ListView 各 15/15、110 项核心自检、25 项传输检查通过。指定 ColumnView 的验收因实际为 ListView 在派发选择前明确失败。源码验收先于发布，未替换已安装程序。详见 [RC6 验收报告](docs/validation/RELEASE_0.14.2_RC6.md)。后续预发行包已发布并重新下载核验，10/10 损坏包反例正确拒绝，隔离安装器回归通过。详见 [发行包验收](docs/validation/RELEASE_0.14.2_RC6_DISTRIBUTION.md)。

2026-12-09 RC7：调度检查点在写入前校验前后快照，拒绝未知 ID、终态或不确定任务重新排队、记录身份和摘要变化。保留 schema 1 及原有显式恢复流程。181 项 XCTest、Debug/Release 原生调度各 38/38、通用 Release、110 项核心自检、68 项协议断言及25项传输检查通过。详见 [RC7 验收](docs/validation/RELEASE_0.14.2_RC7.md)。

2026-12-09 Safari Lab 0.1.4：独立原生通信探针、严格绑定和回执校验、精确 LF 多行验证，已生成开发签名包。RC7 两种 AX 多行写入仍失败。M6-2 四次官方状态查询均已启用，原生送达回调正常；真实浏览器回执与实际 Safari 写入仍未验收。详见 [专项报告](docs/validation/SAFARI_WEB_ENGINE_0.1.4_20261209.md)。

2026-12-09 真实 Safari 追加验收：M6-2 的已签名 Lab 0.1.4 在用户授权的自有本地页面上实际完成 UUID 回执、明确绑定、LF 多行写入和独立精确回读；网页自身证实 input/change 各一次，验收操作期间 ChatGPT 保持前台。仅已选中的可见标签页通过，非活动标签页仍待验收；不代表 AX 多行路径修复或生产网页保存通过。[真实证据](docs/validation/SAFARI_WEB_ENGINE_0.1.4_LIVE_EVIDENCE_20261209.json)。

2026-12-09 真实隐藏标签页追加验收：同一原生窗口的隐藏目标与可见对照页通过写入前后独立网页证据检查；目标精确保留多行内容，input/change 各一次，对照页不变。随后扩展弹窗返回连接、绑定及回执均丢失；未派发独立读取或重复写入，完整隐藏页链路仍待验收。[证据](docs/validation/SAFARI_WEB_ENGINE_0.1.4_HIDDEN_EVIDENCE_20261209.json)。

**2026-12-09 正式发行复核：暂缓。** RC7 通用包重新下载校验及10项损坏包反例全部通过，但原生 AX 多行写入仍失败，独立 Lab 隐藏页回执与回读尚未完整验收；其他正式门禁仍开放。GitHub Latest 保持 0.14.1，未发布新正式版或替换已安装程序。详见[正式发行验收与发布清单](docs/validation/STABLE_RELEASE_READINESS_20261209.md)。

2026-12-09 **UI 优化候选（RC8 / Lab 0.1.5）**：双层专注描边、无障碍动效及对比度适配、双语宿主和紧凑深浅色弹窗。181 项 XCTest、20 项实际专注检查及 64 项打包后 WebKit 界面检查通过。Lab 未签名、不包含在 CLI 通用 ZIP；0.1.5 真实 Safari 和正式发行门禁仍待验收。详见[实际截图与验收](docs/validation/UI_REFRESH_20261209.md)及[候选更新说明](docs/RELEASE_NOTES_0.14.2_RC8.md)。

2026-12-09 M4 本地 Safari Lab 0.1.6：有界 IndexedDB 元数据回执记录、精确回执校验及历史/执行中状态。不恢复授权或重放。路由 40/40、记录策略 9/9、实际自有 WKWebView 数据库与重载 15/15、原有 WebKit 32/32、打包界面 72/72 通过。真实 Safari 扩展生命周期及原生 AX 多行写入仍待解决。[实际证据](docs/validation/SAFARI_WEB_ENGINE_0.1.6_M4_RECEIPTS_20261209.md)。

2026-12-09 M4 Safari Lab 0.1.7：显式绑定总超时及准确令牌撤销；绑定 9/9、路由 40/40、记录策略 9/9、真实数据库与重载 15/15、自有 DOM 34/34、打包界面 74/74 通过。独立未签名构建；真实 Safari 与原生 AX 多行仍待验收。[证据](docs/validation/SAFARI_WEB_ENGINE_0.1.7_M4_BINDING_20261209.md)。

2026-12-09 M4 专注按钮能力检查：列表增加明确的 AX 动作及启用状态证据，具名同步/异步执行前严格复核。192 项 XCTest、Debug/Release 原生各 9/9、搜索 8/8 与 9/9。真实 Safari 工具栏读取成功、按钮启用，但未公布 AXPress；Lab 0.1.7 已开发签名注册并由用户启用，实际绑定及写入仍待验收。未安装新核心。[证据](docs/validation/M4_AX_PRESS_CAPABILITY_20261209.md)。

2026-12-09 M4 Safari Lab 0.1.8：严格原生请求契约、UUID 关联传输回执及无发送 CLI 预检；跨语言 43/43、路由 40/40、绑定 9/9、回执策略 9/9、真实数据库 15/15、自有 DOM 34/34、打包界面 74/74 通过。未签名安装，真实 Safari 回执读取仍待验收。[证据](docs/validation/SAFARI_WEB_ENGINE_0.1.8_M4_NATIVE_CONTRACT_20261209.md)。

2026-12-09 M4 Safari Lab 0.1.9：新增可选终态回执镜像及 UUID 原生历史查询，默认关闭。254 项汇总检查及独立未签名构建通过；独立开发签名构建已核对双目标共享权限及宿主 UUID 查询。系统同时注册 1.1.7 和 1.1.9，真实扩展回执发布仍待验收，已安装 RC7 不变。[签名证据](docs/validation/SAFARI_WEB_ENGINE_0.1.9_M4_SIGNED_MIRROR_20261209.md)。[证据](docs/validation/SAFARI_WEB_ENGINE_0.1.9_M4_RECEIPT_MIRROR_20261209.md)。

### 一、当前项目能力（正式版 0.14.1）

XYZLCU 是本地 macOS CLI/MCP 辅助功能控制器，不是通用远程桌面模拟器。具名专注会话通过语义 AX 控件操作，避免全局鼠标、键盘回退。一个会话绑定一个准确文档窗口；不同应用进程可以并行，同一应用进程的写操作保守串行。

| 能力 | 当前实现及安全边界 | 验收与说明 |
| --- | --- | --- |
| 窗口发现与专注 | PID、准确应用名、Bundle ID 筛选；启动、查询、切换、释放；可选跑边、旧引用失效和切换失败保护 | [使用手册](docs/USER_GUIDE.zh-CN.md) |
| 多智能体独立会话 | 独立 CLI/MCP 具名命名空间、准确窗口绑定；具名模式无共享剪贴板、全局键鼠回退 | [会话验收](docs/validation/INDEPENDENT_AGENT_SESSIONS.md) |
| 窗口独占及并发 | 协作式独占认领、私有记录原子发布、会话锁与应用事务锁、明确忙碌拒绝及陈旧记录恢复 | [所有权](docs/validation/EXCLUSIVE_WINDOW_OWNERSHIP.md)、[并发验收](docs/validation/AGENT_TRANSACTION_STRESS.md) |
| 文本和控件观察 | 实时 AX 树、紧凑编号、条件快照、可写 AXValue 文本替换/插入，内容及光标回读 | [使用手册](docs/USER_GUIDE.zh-CN.md) |
| 原生弹出菜单 | 准确菜单及选项、归属和启用状态验证、选择后回读 | [原生菜单](docs/validation/SCOPED_NATIVE_POPUP.md) |
| 系统文件选择器 | 检查附属面板、侧栏导航、目录展开、准确路径选择、可选行选择、取消和独立确认普通非符号链接文件；面板确认不等于网站上传成功 | [文件面板](docs/validation/SCOPED_FILE_PANEL.md) |
| 原生复杂表格 | 准确 AXIdentifier、AXRows 分页（每页最多 50 行）、滚动比例、可见行索引加准确首单元格文本及选中回读；重复业务记录需额外核验 | [512 行表格验收](docs/validation/SCOPED_TABLE_ROWS.md) |
| 自定义网页菜单 | 单一 AXWebArea 中已打开的有名组、唯一启用按钮、独立状态标记前后变化和菜单关闭回读；生产代码不注入 JS | [WebKit 验收](docs/validation/SCOPED_WEB_CHOICE.md) |
| 原生滑块 | 准确 AXIdentifier、有限数值范围、预期旧值及目标新值、回读；相同值不重复执行，不是任意拖拽 | [滑块验收](docs/validation/SCOPED_RANGE_CONTROLS.md) |
| 异步任务生命周期 | 唯一 UUID、每个命名空间保留最近一份私有记录；区分 API 返回和业务成功；显式确认不确定性须获得两个事务锁 | [任务记录](docs/validation/AX_WORKER_RECEIPTS.md) |
| 工作进程异常恢复 | PID/启动身份、记录年龄及锁瞬时诊断；真实异常退出后保留未决结果，不强制解锁或盲目重试 | [异常退出](docs/validation/AX_WORKER_EXIT_DIAGNOSTICS.md) |
| AX 消息超时 | 显式专注异步 press 支持 250～10,000 ms，记录配置及单调时钟测量的 AX 调用耗时；不等于取消或全命令截止 | [正式版验收](docs/validation/RELEASE_0.13.0.md) |
| 截图及资源治理 | 按需窗口截图、原图/缩略图差分、成功导出才提交基准；每进程最多四份差分像素基准且 96 MiB 预算；帧发布/停止/失败状态同步、拒绝迟到帧及分配失败清理 | [发行说明](docs/RELEASE_NOTES_0.13.0.md)、[验收](docs/validation/RELEASE_0.13.0.md) |
| 安装与回滚 | 客户端和核心配对安装、SHA256、升级与回滚、重连指引；ad-hoc 签名通用包 | [正式发行](https://github.com/brandy2015/XYZLCU/releases/tag/v0.13.0) |
| MCP 就绪检查 | 开发命令 `xyzlcu doctor --mcp`。报告核心二进制与签名、stdio 握手、一次只读 `focus_status`，以及 Codex 或插件注册。二进制或握手失败时退出码为 1。未注册时退出码为 0 并给出警告。这项命令尚未在 macOS 上记录运行结果。 | [MCP doctor](docs/validation/MCP_DOCTOR.md) |
| Agent 操作中心（开发） | 0.15.1-dev.1 菜单栏应用、dry-run/guide、`#N` 复核。尚未发布；本次 Linux 环境未做 macOS 界面验收。 | [开发说明](docs/validation/AGENT_CONTROL_CENTER_0.15.1_DEV1.md) |
| 吸收升级（开发） | 0.15.2-dev.1 覆盖层对截图隐藏、接管/循环保护、延迟基准、私有截图、会话范围。尚未发布；本次仅完成 Linux 策略测试。 | [吸收升级](docs/ABSORBED_UPGRADE.md) |
| 突破升级（开发） | 0.15.3-dev.1 后台按键/点击/滚动、Vision OCR、可选 DOM 桥、Agent 安全开关、统一移动设备控制。尚未发布；本次仅完成 Linux 策略测试。 | [突破升级](docs/BREAKTHROUGH_UPGRADE_0.15.3.md) |

### 二、多智能体独立控制

每个智能体使用不同的会话名和实际窗口编号，仅释放自己建立的绑定。以下窗口编号占位符须替换为实际查询结果。

```sh
XYZLCU_SESSION=agent-a xyzlcu windows --app com.apple.TextEdit
XYZLCU_SESSION=agent-a xyzlcu focus start --window-id ACTUAL_WINDOW_ID --no-border
XYZLCU_SESSION=agent-a xyzlcu observe
XYZLCU_SESSION=agent-a xyzlcu mcp-config
XYZLCU_SESSION=agent-a xyzlcu focus stop
```

| CLI | 专用 MCP 工具 | 用途 |
| --- | --- | --- |
| `focus status` | `focus_status` | 查询当前绑定 |
| `observe` | `observe` | 读取实时控件 |
| `file-panel` | `file_panel` | 检查或操作已验证的附属面板 |
| `table-rows` | `table_rows` | 原生表格分页、滚动或选中行 |
| `web-choice` | `web_choice` | 组内精确选项及状态回读 |
| `range-control` | `range_control` | 原生滑块查询或数值调整 |
| `press --async --ax-timeout-ms 250` | `press`（`async: true`、`ax_timeout_ms: 250`） | 显式专注异步消息超时 |
| `worker-status TASK_UUID` | `worker_status` | 查询最近保留的异步结果 |
| `worker-ack TASK_UUID --accept-uncertainty` | CLI | 独立核对目标后确认不确定性；不代表成功或重试授权 |

实际操作前应查阅能力表中对应文档和参数约束，不猜测 ID、不强制触发禁用控件、不抢占他人绑定，也不能把超时解释为操作未发生。

### 三、实际验收与性能数据

以下为 Apple Silicon 上的历史实测证据，不代表生产环境 SLA。

| 验收项目 | 实际记录 |
| --- | --- |
| [0.13.0 正式版回归](docs/validation/RELEASE_0.13.0.md) | 222 项通过、2 项外部桌面/鼠标活动检查跳过、0 失败（115 项 Swift 单元 + 107 项通过的集成检查）；CLI/MCP 安全回归另行通过 |
| [0.14.0 发行验收](docs/validation/RELEASE_0.14.0.md) | 152 单元；22 组 GUI 专项最终覆盖 264 通过、17 跳过；自检与菜单失败已修复复测，详见报告（分阶段构建证据） |
| [0.14.1 发行验收](docs/validation/RELEASE_0.14.1.md) | 157 单元、22 组 GUI 专项 293 通过，0 跳过、0 失败；实际签名旧版升级与回滚通过 |
| [20 客户端并发](docs/validation/AGENT_TRANSACTION_STRESS.md) | 60 次认领、40 次验证写入，两个原生进程、四个窗口 |
| [50 客户端压力](docs/validation/AGENT_SCALE_SOAK.md) | 39/39 检查；200 次认领（8 成功、192 拒绝）；400/400 独立回读写入、423 次明确忙碌拒绝、50/50 会话清理，压力阶段 45.20 秒 |
| [50 客户端 CLI 延迟](docs/validation/AGENT_SCALE_SOAK.md) | P95：窗口认领 731.64 ms、文本写入 190.09 ms、状态查询 57.52 ms、释放 14.32 ms；含命令及竞争开销 |
| [异步超时](docs/validation/RELEASE_0.13.0.md) | 配置 250 ms，实测 255.02 ms 返回 AX -25204，目标随后仍完成动作一次，重复异步派发被拒绝 |
| [截图生命周期](docs/validation/RELEASE_0.13.0.md) | 5 项预算、5 项帧状态测试，含 1,000 次并发状态操作；截图差分失败恢复通过 |

50 客户端测试不是 50 个独立应用同时运行，也不是 24 小时耐久性测试。测试宿主 RSS 采样不是控制器堆内存检测。96 MiB 仅限定保留的差分像素缓冲区，不是整个进程的内存上限。

### 文件面板修复候选（尚未进入正式发行包）

| 能力 | 实际验收 |
| --- | --- |
| 多列 ColumnView | 通过已选祖先目录链证明唯一活动文件列和准确提供方路径，原生测试面板验收通过。 |
| 显式原生文件项打开 | `file-panel --open-path PATH` / MCP `open_path`；不强制确认禁用按钮，不使用全局输入。真实测试文件接收回调及文件类型拒绝已验证。 |
| Safari 上传 | Safari 已在前台时，一张 8-bit JPEG 经 App Store Connect 接收，刷新后截图仍存在；原 16-bit PNG 尝试失败。完全后台上传和差异的唯一根因仍待验证。 |

详见 [M62 实测记录](docs/validation/M62_FILE_PANEL_FOLLOWUP_20261207.md)。公开发行的 v0.13.0 安装包保持不变。

### 四、0.14.0 已交付能力与开发历史

| 阶段 | 状态 | 范围及验收 |
| --- | --- | --- |
| MCP stdio 消息边界 | dev.1 已实现 | 每条 LF 消息 1 MiB 上限、16 KiB 分块；整行拒绝超限、非法 UTF-8 及不完整 EOF，恢复后续请求；120 项单元、1,000 条连续 Ping 通过。[专项报告](https://github.com/brandy2015/XYZLCU/blob/e5f3304e73943e39d183e1516196a950a5b18777/docs/validation/BOUNDED_MCP_FRAMING.md) |
| AX 观察资源治理 | dev.2 已实现 | 单节点子项最多 256、内容发现 2,500、紧凑树 5,000；入队前去重，`resourcePartial` 标识不完整，禁止不完整结果报告未变化；122 项单元、宽树 9/9、焦点读取 9 通过/1 跳过。[专项报告](https://github.com/brandy2015/XYZLCU/blob/e5f3304e73943e39d183e1516196a950a5b18777/docs/validation/BOUNDED_AX_OBSERVATION.md) |
| 异步 AX 路径预算 | dev.3 已实现 | 最多 20,000 个去重节点、每父节点 1,024 子项、64 层路径；工作进程逐级读取单个子节点。125 项单元、32 项多会话、4 项超宽视图检查通过，2 项指针检查跳过。[专项报告](https://github.com/brandy2015/XYZLCU/blob/26759418c9060914daba0382785176b54bff6abb/docs/validation/BOUNDED_ASYNC_AX_PATH.md) |
| 专注 AXPress 搜索预算 | dev.4 已实现 | 主搜索 12,000 节点、每父节点 2,048 子项、每候选后代文本 100 节点及累计 24,000；不完整搜索拒绝。128 项单元及 78 项集成检查通过，零失败/跳过，含真实 2,100 按钮视图。[专项报告](https://github.com/brandy2015/XYZLCU/blob/d7a270e8d3b796645439d6b2845a25d90bbd1d75/docs/validation/BOUNDED_SCOPED_PRESS_SEARCH.md) |
| 专注原生下拉菜单搜索预算 | dev.5 候选 | 初始候选及窗口菜单搜索每次最多 12,000 节点、每父节点 2,048 子项；菜单项搜索最多 1,024 次节点准入。129 项单元、6 项边界集成检查通过；实际选项切换因输入活动不确定而拒绝，待验收。[专项报告](https://github.com/brandy2015/XYZLCU/blob/c2d10b0ca0b77589b16fcb543303deb138621d1e/docs/validation/BOUNDED_SCOPED_POPUP_SEARCH.md) |
| 专注滚动搜索与写入保护 | dev.6 已实现 | 主搜索每次 12,000 节点、每父节点 2,048 子项；坐标备用搜索 1,200 节点/20 层；双轴预检查、有限数值计划、写前身份复核及写后读回；132 项单元、8 项滚动、8 项按压、6 项菜单边界、7 项原生菜单切换检查通过。[专项报告](https://github.com/brandy2015/XYZLCU/blob/a94490f89a1d2a27cca36f157a1e062268f951d8/docs/validation/BOUNDED_SCOPED_SCROLL_SEARCH.md) |
| 传统 AX 查找、菜单及完整树预算 | dev.7 候选 | 查找 20,000 节点/每父节点 2,048；菜单 6,000 节点、32 层路径、8 KiB；完整树 3,000 节点/64 层、部分结果标记。134 项单元通过，传统 AX 最终专项 7 通过/1 跳过；真实传统菜单尚未验收。[专项报告](https://github.com/brandy2015/XYZLCU/blob/c718ab2f96e26a8e80c57c1e7fe26742d8ae5e8d/docs/validation/BOUNDED_LEGACY_AX.md) |
| 传输截止时间与防重放 | dev.8 第一阶段 | C/Swift socket 单调时钟预算、过期请求派发前拒绝、损坏回复不回退、CLI/MCP 批处理步间预算；134 单元及 15 专项通过。[报告](https://github.com/brandy2015/XYZLCU/blob/9644312fae3c2ad9e3fad45cac34a00c4d365a89/docs/validation/TRANSPORT_DEADLINE.md) |
| 命令协作式截止时间 | dev.8.1 候选 | 继承单调时钟 wire deadline，专注 AX 写入、worker 启动和关键搜索/等待检查；136 单元、25 传输与命令/批处理检查、78 GUI fixture 检查通过，3 跳过。未实现同步 AX IPC 强制取消。[报告](https://github.com/brandy2015/XYZLCU/blob/bc252f65db6f14efd261597683f7cb4ce685b6df/docs/validation/COMMAND_DEADLINE.md) |
| 其余 AX 写入与派发 | dev.8.2 候选 | Core 直接 AX 动作/属性写入统一经派发前截止检查；仅明确不支持才允许可选回退，禁止 PID 输入后重复粘贴，释放事件仍须通过策略检查。138 单元、Debug/Release 各 25 传输检查及 20 客户端压力通过。[报告](https://github.com/brandy2015/XYZLCU/blob/a204022f8505572d45c222293a121e7515a6b93a/docs/validation/REMAINING_AX_DISPATCH.md) |
| 深度搜索与观察预算 | dev.8.3 候选 | 深度搜索/文本存在性、窗口解析、坐标备用查找和指纹采样增加边界；不完整搜索不能证明不存在。138 单元、25 传输及 76 GUI 检查通过。[报告](https://github.com/brandy2015/XYZLCU/blob/2cbef089747d0ed109486ad152264fe6c236a9f8/docs/validation/BOUNDED_DEEP_OBSERVATION.md) |
| 专注文本等待独立进程 | dev.8.4 候选 | 显式启用的守护进程单条 wait-text；100～10000 ms 预算，输出合计 1 MiB。600 ms 原生阻塞复测 606.59 ms 返回，下一条查询 53.11 ms。[报告](https://github.com/brandy2015/XYZLCU/blob/71789da709bf4440ea440bf931a6b2cdeee4644c/docs/validation/ISOLATED_WAIT_TEXT.md) |
| 其他专注读取隔离 | dev.8.5 候选 | find、value、选择器 wait 复用有界读取进程；禁止缓存引用和菜单范围。141 单元、50 传输/路由、33 GUI 通过，1 项指针检查跳过。[报告](https://github.com/brandy2015/XYZLCU/blob/0e957d6e86e9fab025ff2b687976e0b661039bf3/docs/validation/ISOLATED_READ_ROUTES.md) |
| 命名智能体批次调度 | dev.9 基础 | 独立 schedule JSON 计划，最多 32 任务、1～4 worker，同 PID FIFO、跨 PID 并行，监督进程超时后子进程保留准入锁。仅指定读取与精确 set-text。144 单元、50 传输/路由、61 GUI 通过。[报告](https://github.com/brandy2015/XYZLCU/blob/1e63f2045c121698340899a73a72dd7ae3fa3919/docs/validation/SCHEDULER_FOUNDATION.md) |
| 调度优先级与依赖图 | dev.10 候选 | 优先级 0～9、显式 DAG 与隐式同 PID FIFO、派发前环路检测、传递失败传播及 blockedBy。146 单元、50 传输/路由、63 GUI 通过，2 项指针跳过。[报告](https://github.com/brandy2015/XYZLCU/blob/2984f68e0c8404f27d28b3cd26631f284727eae6/docs/validation/SCHEDULER_DAG.md) |
| 自适应调度准入 | dev.11 候选 | 显式启用 adaptive，CPU 采样与内存压力通知、有限槽位及恢复滞回、非抢占背压。149 单元、50 传输/路由、66 GUI 通过。[报告](https://github.com/brandy2015/XYZLCU/blob/79a9378cbdc422a9bad57f122908ff84cb566372/docs/validation/ADAPTIVE_SCHEDULER.md) |
| 调度元数据历史与恢复 | dev.12 候选 | 显式 batch_id、私有原子快照、状态/历史/恢复命令，不重放，最多 128 条记录。152 单元、50 传输/路由、69 GUI 通过。[报告](https://github.com/brandy2015/XYZLCU/blob/aee7286bfb9c19a306f3ccd892b88d45b1bd5d5d/docs/validation/SCHEDULER_JOURNAL.md) |
| 全链路时间预算 | 规划中 | 分阶段截止、超时诊断和安全恢复，不承诺目标业务操作取消 |
| 多智能体任务调度中心 | 规划中 | 会话队列、优先级、依赖、资源限额、派发前取消及未决结果 |
| MCP 传输健壮性 | 规划中 | 守护进程 Socket 消息边界、慢速和不完整发送、参数校验及连接恢复 |
| 原生管理面板 | 规划中 | SwiftUI 会话、任务、资源、权限和日志管理，保留 CLI/MCP |
| 应用专用适配 | 规划中 | 动态网页表单、Safari/Finder/Xcode/Chrome 兼容性及提供方支持的语义重排 |
| 资源和发行验收 | 规划中 | TSan、Instruments、长时间截图/MCP/AX 测试、Intel 真机、Developer ID 公证及签名更新校验 |

0.14.0 纳入 dev.1～12 已实现的有界搜索、传输及读取隔离、独立批次调度、优先级、DAG、自适应准入和元数据历史恢复。常驻任务中心、额外交互节奏和一般 IPC 取消仍未实现；见[发行验收](docs/validation/RELEASE_0.14.0.md)。

真人交互兼容性（P1）已列入[待开发清单](docs/TODO.md#待开发交互兼容性与操作节奏)：响应感知点按节奏、事件配对、应用级限速及受限时人工接管。尚未实现，不承诺规避反自动化限制。

### 五、限制与长期路线

具名会话属于同一 macOS 用户内的协作隔离，而不是系统安全沙箱。目标应用可能自行激活或在 API 返回错误后继续执行。仅明确的派发前忙碌拒绝可在重新核对目标后考虑有限重试；任务记录、空闲锁、超时或确认不确定性都不能证明业务完成或未执行。尚未交付任意拖放、所有网页控件、通用取消、正式发行版中的 Safari 禁用上传确认通用修复、无竞争/无泄漏保证、Intel 真机验收；正式包仍为 ad-hoc 签名，未公证。开发版 AX 观察预算不覆盖写操作搜索或整进程 RSS，不完整投影不能证明不存在或唯一性。紧凑 CLI 参数被误识别为应用提示的问题已记录，尚未修复。

长期建议路线：0.14.x 稳定性与调度基础 → 0.15.x 应用适配 → 0.16.x 可恢复工作流 → 1.0 成熟管理、签名发行与广泛验收。以上均为工程目标，不是已完成能力或发布日期承诺。

## 在智能体的聊天框里试用

第一次连接时，按你使用的客户端选择接入步骤。[Codex、Claude 和 Cursor 入门指南](docs/AGENT_QUICKSTART.zh-CN.md)

如果已经连好，把下面这句话发给助手。它只查询状态。

> 请调用 XYZLCU 的 `focus_status` 工具，告诉我现在是否已经选中了一个窗口。

## 0.14.1 本地多客户端调度服务

显式运行 `xyzlcu schedule-service`，再由其他终端调用发行包中的 `python3 scheduler_client.py status`、`submit plan.json` 或 `stop`。提交计划须带唯一 batch_id；可选 interaction_interval_ms（0～5000）控制已验证精确文本写入后的同 PID 间隔。停止服务撤销等待批次，已取出的批次继续按原有规则执行；需要取消当前批次中未派发的任务时使用 schedule-cancel。队列仅在内存，禁止自动重放；详见[发行验收](docs/validation/RELEASE_0.14.1.md)。

## 安装与升级

### 最新预发行版：0.14.2-rc.9

[通用安装包](https://github.com/brandy2015/XYZLCU/releases/download/v0.14.2-rc.9/xyzlcu-v0.14.2-rc.9-macos-universal.zip) · [SHA256 校验文件](https://github.com/brandy2015/XYZLCU/releases/download/v0.14.2-rc.9/SHA256SUMS)

发布时间：2026-12-09 23:15:11（北京时间）。安装包 2,242,987 字节；SHA-256：`4b2183f1c40dbc6161d11c6e6db71298463381ee3c40c0e8b712bf3a3aabda21`。两个文件须来自同一发行版。安装前正常完成任务，断开空闲 MCP 客户端并正常停止空闲服务，不强行停止正在写入的进程，不删除检查点。校验失败时停止安装。

    shasum -a 256 -c SHA256SUMS
    unzip xyzlcu-v0.14.2-rc.9-macos-universal.zip
    cd xyzlcu-v0.14.2-rc.9-macos-universal
    python3 install_pair.py --from-build .
    export PATH="$HOME/.local/bin:$PATH"
    xyzlcu --client-version
    xyzlcu --version
    xyzlcu doctor --mcp

预期客户端与核心分别显示 `xyzlcu-client 0.14.2-rc.9` 和 `xyzlcu 0.14.2-rc.9`。安装后重新连接 MCP。需要回退时，在解压目录使用相同安装前缀执行 `python3 install_pair.py --rollback`，前提是存在完整旧版且调度元数据兼容。保留备份；如拒绝降级，不删除数据绕过保护。RC9 采用 ad-hoc 签名，尚未公证或完成 Intel 真机运行验收。Safari Lab 0.1.10 是独立源码及未签名构建，不在 CLI 安装包内；两条 Safari 原生多行写入仍失败。[整合验收](docs/validation/UNIFIED_RC9_20261209.md)。

### 推荐正式稳定版：0.14.1

在仓库首页打开 **Releases → v0.14.1 → Assets**，将 `xyzlcu-v0.14.1-macos-universal.zip` 和 `SHA256SUMS` 下载到同一文件夹。安装包含 Apple 芯片和 Intel 芯片的通用二进制；Intel 真机运行待验收。安装时需要 Python 3。

在存放这两个文件的文件夹打开终端，先校验安装包。

```sh
shasum -a 256 -c SHA256SUMS
```

看到 `xyzlcu-v0.14.1-macos-universal.zip: OK` 后，再解压并安装。如果校验失败，从同一个版本页重新下载这两个文件。

```sh
unzip xyzlcu-v0.14.1-macos-universal.zip
cd xyzlcu-v0.14.1-macos-universal
python3 install_pair.py --from-build .
export PATH="$HOME/.local/bin:$PATH"
xyzlcu --version
```

看到 `xyzlcu 0.14.1` 即可开始使用。安装器会校验客户端和核心程序，并一起安装。`export` 在当前终端生效。若希望以后在 zsh 中也能直接输入 `xyzlcu`，把这行加入 `~/.zshrc` 一次即可，也可以用 `"$HOME/.local/bin/xyzlcu"` 运行。

升级时使用同一个安装器。需要恢复上一次完整安装时，在解压目录运行 `python3 install_pair.py --rollback`。升级或回退后，重新连接已打开的 MCP 会话。已在运行的守护进程也可能需要重启。

如需从源码构建，准备好 macOS 命令行编译工具，在对应版本的源码目录执行 `./build.sh --install`。要先在项目内试用，运行 `./build.sh`，然后使用 `./build/xyzlcu`。源码目录也提供 `./build.sh --rollback` 回退。

## 在终端试用一个窗口

1. 打开“文本编辑”，选择**文件 → 新建**，让空白文稿成为“文本编辑”中最靠前的一份，再切回终端。下面两条命令只查询辅助功能授权、列出“文本编辑”的可见窗口。

   ```sh
   xyzlcu check --permission accessibility
   xyzlcu windows --app com.apple.TextEdit
   ```

2. 查看输出中的 `"accessibility": true`。如果是 `false`，按 `responsibleProcessInfo` 中的应用名，在**系统设置 → 隐私与安全性 → 辅助功能**中为它开启权限，再回到同一终端复查。这个文字示例只需要辅助功能权限。

3. 选中“文本编辑”最靠前的文稿，查看窗口状态和控件。若已打开多份文稿，要精确指定其中一份，可在启动命令末尾加上 `--window-id N`，将 `N` 替换为第一步窗口列表里对应的 `id`。

   ```sh
   xyzlcu focus start --app com.apple.TextEdit
   xyzlcu focus status
   xyzlcu observe
   ```

4. 确认选中的是刚建的空白文稿。状态中应显示 `"active": true` 和 `"available": true`，跑边可用时会标出目标。下一条写入命令会替换文本区域的全部内容。如果只想体验读取，直接运行 `xyzlcu focus stop` 即可结束。

   ```sh
   xyzlcu set-text --role AXTextArea "周四 15:00 开会"
   xyzlcu focus stop
   ```

现在空白文稿里应能看到写入的会议时间。结束专注后，窗口会释放，跑边也会消失。下图演示如何在两份已打开的文稿之间切换，让每次写入都落到选中的窗口。

![XYZLCU 在左窗写入会议时间，再把跑边切到右窗更新待办事项](docs/focus-demo.gif)

专注期间，你可以切到别的应用继续用鼠标。要让 XYZLCU 改另一份文稿，在结束专注前运行 `xyzlcu focus switch --window-id N`，其中 `N` 是第二份文稿的实际窗口编号。切换失败会保留原选择。如果使用编号定位控件，切换后重新运行 `xyzlcu ax --compact` 获取新编号。

**自 0.12.2 起。** 终端和 MCP 的 `windows` 都支持按进程号、完整应用名或应用标识筛选。省略筛选条件时会列出不同应用的窗口。跑边跟随窗口移动和缩放，被遮挡的部分会隐藏，系统开启“减少动态效果”时使用静态边框。跑边启动失败时仍可操作已选窗口，`focus status` 会显示 `borderStatus` 为 `unavailable`。如需关闭跑边，启动专注时加上 `--no-border`。

## 连接 MCP 客户端

在刚才能正确显示版本的终端中运行以下命令。

```sh
xyzlcu mcp-config
```

命令会打印本机 stdio MCP 服务的配置。若客户端支持 `mcpServers` 格式的 JSON，将生成的 `xyzlcu` 条目合并到现有服务列表。若客户端分别填写各字段，选择 **stdio**，服务名填 `xyzlcu`，启动命令填输出中 `command` 的完整路径，参数只填一个 `mcp`。重新连接客户端后，可在客户端内依次调用下列工具。示例中的窗口编号要用 `windows` 返回的实际编号，写入示例请选用空白文稿。

| 工具 | 参数 | 效果 |
| --- | --- | --- |
| `check` | `{"permission":"accessibility"}` | 查看当前客户端应授权的应用和授权状态。 |
| `windows` | `{"app":"com.apple.TextEdit"}` | 只列出“文本编辑”的可见窗口。 |
| `focus` | `{"action":"start","window_id":123}` | 选中文稿并启动跑边。 |
| `focus_status` | `{}` | 查看所选窗口和跑边状态。 |
| `observe` | `{"snapshot":true}` | 读取当前控件，可比较时会返回快照标识。 |
| `set_text` | `{"role":"AXTextArea","text":"周四 15:00 开会"}` | 替换所选文稿文本区域的内容。 |
| `focus` | `{"action":"stop"}` | 结束专注。 |

向 `focus` 传入 `{"action":"start"}` 会选中当前前台应用最靠前的普通窗口。传入 `{"action":"switch","window_id":456}` 可以切换目标。反复观察同一窗口时，可以把上一次的快照标识传给 `observe`，格式为 `{"since":"TOKEN"}`。每次都会重新读取控件，摘要相同时可省略重复文本。部分 Chrome 和 Electron 应用按需提供网页控件，适用时可在专注响应的 `webAccessibility` 字段查看结果。

## 检查 MCP 是否就绪

在客户端所在的 Mac 上，确认 `xyzlcu --version` 能输出版本后运行：

```sh
xyzlcu doctor --mcp
```

命令向标准输出打印一份 JSON，并在标准错误输出同一段摘要。报告分四层：`binary`、`mcp`、`tool`、`registration`。

| 层 | 能区分的情况 |
| --- | --- |
| `binary` | 将要检查的核心程序。若运行中的二进制旁边有 `.xyzlcu-install/active/xyzlcu-core`，就检查那个文件。报告包含版本；`codesign` 显示 ad-hoc 时会注明。 |
| `mcp` | stdio 子进程接受了 `2024-11-05`、`2025-03-26` 和 `2025-06-18` 的 `initialize`，并完成 `ping` 与 `tools/list`。 |
| `tool` | 只读 `focus_status` 已返回。这次探测不会启动、切换或结束专注，也不使用共享守护进程。 |
| `registration` | `~/.codex/config.toml`、`~/.agents/plugins/marketplace.json` 或 `~/.codex/plugins/` 里是否有已启用的 `xyzlcu`。 |

退出码 1 表示二进制无法运行、握手失败，或 `focus_status` 失败。退出码 0 且 `registration.status` 为 `warn` 表示服务本身有响应，但客户端尚未注册或已停用。`sessionTypeDetected` 为 false：ChatGPT 的 Instant 和 High 对话不会执行本地 MCP。需要调用 xyzlcu 时，请使用 Codex、本地 Work，或 Secure MCP Tunnel。报告正文是英文。构建和测试步骤见 [MCP doctor 说明](docs/validation/MCP_DOCTOR.md)。

## 按功能检查权限

从实际执行操作的客户端检查授权。macOS 认定的授权宿主可能是终端、MCP 客户端，或者启动守护进程的应用。`responsibleProcessInfo` 会显示应在 **系统设置 → 隐私与安全性** 中查找哪个应用。

| 操作 | 终端检查命令 | MCP 的 `check` 参数 |
| --- | --- | --- |
| 读取控件、编辑文字 | `xyzlcu check --permission accessibility` | `{"permission":"accessibility"}` |
| 截取窗口画面 | `xyzlcu check --permission screen-recording` | `{"permission":"screen-recording"}` |
| 录制操作时监听输入 | `xyzlcu check --permission input-monitoring` | `{"permission":"input-monitoring"}` |

`check` 和不带参数的 `request` 都只读取状态。无锁时，可用 `xyzlcu request --permission accessibility` 之类的命令主动申请一项缺失权限。在后台或专注会话中，根据 `settingsGuidance` 提示的位置开启授权，再在原客户端复查即可，当前窗口绑定会保留。部分 MCP 客户端还会在执行工具前单独询问是否允许操作。

本地构建默认采用临时签名（ad-hoc）。已有固定签名身份时，可在构建前设置 `XYZLCU_CODESIGN_IDENTITY`。更换签名身份、安装目录结构或启动宿主后，macOS 可能重新评估原有授权。

## 窗口截图与兼容范围

需要截取指定文稿时，使用 `windows` 返回的进程号和窗口编号运行 `xyzlcu lock --pid PID --window-id N`。调用 `xyzlcu screenshot --out window.png` 保存截图，完成后用 `xyzlcu unlock` 释放窗口锁。仅用于截图的锁可以使用宿主的录屏权限，即使锁定结果显示 `axWindow: false` 也能走这条路径。截图默认按需获取。如需预热，可在启动守护进程前设置 `XYZLCU_PREWARM=1`。

专注模式需要可见窗口，后台操作依赖目标控件支持对应的辅助功能动作。某些应用会在响应动作时自行切到前台。普通窗口锁使用辅助功能操作或向指定进程投递输入。无锁的全局输入需要显式放行，或指定并验证已在前台的目标。`--assert-no-contention` 比较命令执行前后的鼠标位置与前台应用。两次观察之间，进程或窗口仍可能变化。详见[安全说明](SECURITY.md)。

独立的 practical 截图接口要求 macOS 14.2 或更高版本、宿主已有录屏权限，以及可信调用方提供的窗口绑定。该接口会在捕获前后检查窗口所有者和位置。`capabilities --json`、`identity-observe` 和 `identity-check` 提供进程诊断。普通专注、输入和截图使用各自的接口。详见 [practical 截图契约](docs/IDENTITY_PROOF_PRACTICAL.md)。

## 验证与历史版本

运行 `./scripts/unit_test.sh` 可执行不操作桌面的单元测试。构建后运行 `./scripts/selftest.sh` 可检查命令行、MCP 和 `xyzlcu doctor --mcp`。以下两组实测会创建临时测试窗口，建议从需要验证授权的宿主中执行。

```sh
python3 -B scripts/identity_integration_test.py build/xyzlcu-core --focus
python3 -B scripts/identity_integration_test.py build/xyzlcu-core --lock-capture
```

历史配对测试使用含 144 个按钮的窗口，每个版本、每种场景计时 16 次 MCP 调用。从 0.12.0 到 0.12.1，`wait_text` 查找靠前标签的中位耗时从 5.54 降至 1.54 毫秒，查找靠后标签从 16.64 降至 7.53 毫秒。可用 `python3 -B scripts/identity_integration_test.py /path/to/older/xyzlcu-core --text-wait-perf build/xyzlcu-core build/text-wait-results.json` 在自己的机器上比较。参见[更新记录](CHANGELOG.md)和[贡献指南](CONTRIBUTING.md)。

选择窗口、常用操作和错误处理请见[中文使用手册](docs/USER_GUIDE.zh-CN.md)。

XYZLCU 受 [LCU](https://github.com/amontlabs/lcu) 启发并独立实现。参见[许可证](LICENSE)。

## 已整合的历史开发能力：Safari 后台控件（0.14.2-dev.1）

识别附着式分栏文件选择器，严格验证文件绝对路径；当 AX 返回错误时独立回读选择结果，不重试。158 项 Swift 测试及 11 项原生分栏面板测试通过。真实 Safari 已准确选中文件，但确认按钮仍禁用，已取消上传。显式 AX 选区文本替换实验未通过真实 WebKit 多行回读（6 通过、1 失败）。不是稳定版，也不是通用后台上传或填写能力，未替换已安装版本。见[实际验收记录](docs/validation/BACKGROUND_SAFARI_CONTROLS.md)。

## 已整合的独立 Safari 网页引擎实验版（0.1.0–0.1.3 历史检查点；当前 0.1.10 见上文）

仅本地回环测试页面，采用 Safari 官方扩展与原生消息接口。真实隐藏 WebKit 网页测试 18/18，模拟后台路由测试 14/14，无签名 arm64、Swift 6 宿主及扩展编译通过。0.1.0 初始检查点尚未完成真实 Safari 验收；后续签名检查点见上文，真实消息投递及非活动标签页验收仍待完成；不控制正式网站或上传文件。稳定版 0.14.1 保持不变。参见[实验说明](Integrations/SafariWebEngine/README.md)及[实际验证](docs/validation/SAFARI_WEB_ENGINE_LAB.md)。

M6 签名检查点：独立实验版已通过 Apple Development 签名、沙盒、Hardened Runtime、系统扩展注册与 Safari 官方禁用状态回读。使用官方异步接口修复 Swift 6 回调执行器崩溃。仍需用户显式启用扩展及真实 Safari 后台投递验收；稳定版 0.14.1 不变。

签名实验版新增 --xyzlcu-lab-open-settings 一次性设置入口，M6 Safari 扩展设置已实际显示该实验版。仍需用户勾选启用；不自动授予权限。

M6 已签名 Safari 实验版采用用户确认的透明玻璃窗口图标；实际扩展设置列表、详情显示及启用状态均已核验。当前 Git 资源为小尺寸检查点，完整高清母图仍待传入。见[品牌资源说明](Assets/Brand/README.md)。

### main 整合能力与验收边界

| 开发能力 | 本次实际验收 |
| --- | --- |
| 调度生命周期及检查点恢复 | 38 项独立夹具检查通过；未注册生产服务或迁移真实状态 |
| MCP 就绪诊断 Doctor | 单元测试及隔离 CLI/MCP 诊断通过；未改变专注会话或真实客户端配置 |
| 文件面板 | 14 项原生 ListView 夹具通过；旧分支 ColumnView 与显式文件项打开验收仍是历史证据，整合版需独立验证 |
| Safari Web Engine Lab | 0.1.3 状态策略 8/8、模拟路由 21/21、自有 WebKit 27/27 及独立构建通过；真实 Safari 链路仍待验收 |
