# GitHub 同类项目跟进 · 2026-12-29

开发分支 `feat/peer-updates-20261229` 从 `5069c0131126ecc11cdd97030666e9c8c3ab8270` 分出。开发标识为 `2.0.0-dev.20261229`，构建号 48。稳定渠道 v1.1.7 和预发布 v2.0.0-rc.3 均不含本页新增功能。运行测试时直接使用本分支核心，勿混用已安装的常驻进程。

## 快速审阅

**优先看第 1、2、4、16 项。** 前三项解决窗口操作中常见的编号失效、重复传输和操作后确认问题。第 16 项解决一个客户端迟迟不发送完整请求时，其他客户端也跟着超时的问题。

| 使用场景 | 变化和验证入口 |
| --- | --- |
| 选中窗口后，怕编号指向另一个按钮 | [带代次的引用](#guarded)供一次操作尝试。配合[控件提示](#labels)和[单行标签](#quoted)核对目标。 |
| 等待窗口变化，减少重复内容 | [增量返回](#delta)在一次原生窗口实测中将无变化响应从 4,352 字节降至 1,442 字节。[等待变化](#wait)最多等待 2 秒。 |
| 写入之后核对结果 | [操作后观察](#after)返回新状态。[普通文本框核验](#check)连续读取三次，结果不含正文。业务是否保存仍需单独检查。 |
| 检查菜单、快捷键、表格和图片文字 | [菜单勾选状态](#menu)、[快捷键歧义](#shortcut)、[首行索引 0](#schema)和[单窗口短语识别](#ocr)均有原生窗口测试。 |
| 多客户端使用同一服务 | [慢连接隔离](#peers)保留串行执行。可[明确要求共享进程](#strict)并校验[MCP 只读结果](#mcp)。 |
| 安装配置和升级排错 | [写入前复核 Codex 配置](#registration)，避免覆盖其他编辑。[升级诊断](#upgrade)限制日志和缓存体积。 |

**仍需注意**　独立 MCP 占用截图资源时，另一个关闭共享服务的 CLI 在本机复现了截图失败。共享进程交替读取通过。详见[成功、跳过和失败记录](#ocr)。本分支未发布，未做 Intel 真机或 macOS 13 真机验证。

### 无需安装的本地复查

在本分支根目录执行。以下命令只构建开发版、使用合成数据或临时 Unix 套接字，不连接当前安装中的服务，无需授权控制其他应用。

```sh
swift test --jobs 2
python3 -B scripts/observation_delta_test.py
python3 -B scripts/mcp_read_contract_test.py .build/debug/xyzlcu-core
python3 -B scripts/transport_deadline_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu
```

原生界面和 OCR 验证另见各节。它们使用自建临时窗口，依赖本机已有权限。早期小节保留当批测试数量、失败经过和当时的代码范围。

## 取舍

首次核对 GitHub 于 2026-12-28 16:43 UTC。下表按 GitHub 公布的 UTC 日期记录。独立实现，未引入第三方运行库、服务、安装脚本、权限申请或外部模型。版本条目指公开发行说明，另列的提交只说明相应代码变动。

| 项目及原始证据 | 有用的变化 | 本分支取舍 |
| --- | --- | --- |
| [Peekaboo 的快照归属](https://github.com/openclaw/Peekaboo/blob/dc7e3b2329086d95baf5d789b2a87b72838e0589/docs/automation.md) · [v4.11.1，12 月 23 日](https://github.com/openclaw/Peekaboo/releases/tag/v4.11.1) | 区分生成快照的进程，核对实际写入和菜单结果 | 先解决共享编号被下一次观察复用的问题。沿用本机进程和专注会话，不增加远程桥接 |
| [agent-desktop v1.4.1，12 月 9 日](https://github.com/vercel-labs/agent-desktop/releases/tag/v1.4.1) · [12 月 16 日提交](https://github.com/vercel-labs/agent-desktop/commit/400844799c56fc9b83bad451794d69c01fde7dd7) | 输入回读、让观察共用调用方的超时预算 | 紧凑树遍历检查现有命令截止时间。保留一次派发，不自动补发文本尾部 |
| [agent-browser v0.45.1，12 月 15 日](https://github.com/vercel-labs/agent-browser/releases/tag/v0.45.1) | 操作后返回小段快照差异 | 实现局部 AX 差异，避免浏览器调试通道和页面权限 |
| [DeskDive v0.5.0，12 月 25 日](https://github.com/lymvista/DeskDive/releases/tag/v0.5.0) · [v0.5.2，12 月 26 日](https://github.com/lymvista/DeskDive/releases/tag/v0.5.2) | 单窗口工作流、逐步准入和客户端状态隔离 | 优先处理目标绑定与本地流程校验。继续使用 stdio |
| [Freefall v0.3.2，12 月 26 日](https://github.com/walidboulanouar/freefall/releases/tag/v0.3.2) · [12 月 27 日提交](https://github.com/walidboulanouar/freefall/commit/39a6b9e3597bed476619f4ab58eea4e576398c03) | 补足确认环节，任务清单跳过勾选项 | 继续逐次审核外部窗口计划，避免自动执行文档内的指令 |
| [Opensky v0.9.19，12 月 28 日](https://github.com/saadkamal/opensky/releases/tag/v0.9.19) | 多语言输入及停止语句、目标窗口变化时停止打字 | 使用本机合成文本测试。不开麦、不改变输入法或听写设置 |
| [LCU v0.18.1，12 月 23 日](https://github.com/amontlabs/lcu/releases/tag/v0.18.1) | 调整特定客户端里的工具说明 | 本项目没有相同插层，保持已有 MCP 接口 |
| [UltraDive v0.8.1，12 月 27 日](https://github.com/ReallyFloppyPenguin/UltraDive/releases/tag/v0.8.1) · [延迟到达的指针事件](https://github.com/ReallyFloppyPenguin/UltraDive/commit/2b1305103d2205379bc14141a35066c7f11e0e1f) | 区分自动操作产生的延迟移动事件和用户接管 | 本项目派发前采样当前位置。忽略近期坐标可能漏掉用户主动移动，本轮保留原接管规则 |

<a id="guarded"></a>
## 1. 只在当前观察中有效的编号

同一专注窗口连续读两次，即使两个摘要完全相同，也可能对应不同的一组控件。开启 `observe --guard-refs` 或 MCP `observe` 的 `guard_refs: true` 后，在同一常驻进程内直接复制 `elements[].ref`。仅在 `refsAvailable=true`、目标明确、没有截断时使用。普通 `observe` 和 `ax --compact` 仍提供传统短编号，每次重新编号都会废止上一批。文本摘要中的方括号序号只供对照。

1. 按 [专注窗口流程](../../AGENTS.md) 检查原会话并绑定自己创建的空白窗口。不要停掉其他客户端的会话。
2. 在当前 MCP 进程调用 `observe`，参数为 `{"guard_refs":true,"max":300}`。选唯一明确的控件。不要手拼、缩短或猜测编号。
3. 按需将该字符串作为 `dry_run` 的 `ref`，核对角色、窗口、位置和标签。预览不授予操作权限。
4. 确认后传给 `act`，选择 `press` 或携带非空 `text` 的 `set_text`。本轮编号只覆盖一次进入目标解析的写操作。操作后重新观察目标的实际状态。出错或超时均不得直接重放。结束时只释放自己创建的会话。

进程内保存当前一批的随机标识、专注会话、窗口、启动时间、通道及标签元数据摘要。校验完整的子角色、标题、描述和标识，不把字段值当成标签。单项标签超过 8192 字节、命令中断、观察被截断或控件访问不完整时不发布新可用编号。切换、重新编号和消费会让旧编号失效。多个客户端若共用同一个守护进程，也会共用最近一批编号。编号没有独立授权能力，无法阻止应用在复核和派发的间隙改变状态。

`STALE_OBSERVATION` 提示编号或会话已变。`ELEMENT_LABEL_CHANGED` 表示完整标签元数据无法匹配。不要改用坐标或删去后缀。普通会话的 `act` 只接受有效参数。带保护的文本写入限制为 AX。命名会话保留原有命令白名单，不新增全局、PID 或剪贴板输入。

### 第一批验收

本机 Apple Silicon，macOS 27.3，Xcode 27.3，Swift 6.4.4。部署目标为 macOS 13。运行前已获测试宿主的辅助功能授权。所有 AX 操作只使用本轮创建的临时 AppKit 窗口。

| 测试 | 结果 |
| --- | --- |
| `swift test --jobs 5` | 基线 599 项，第一批 601 项通过 |
| `--observation` | 15 项通过。两个独立 MCP 进程、相同序号跨轮、剥掉后缀、错误动作类型、同位置第 71 字符变化、原位替换字段、输出限制和 300 个按钮的宽树。计数 0 → 1，中文、表情及组合字符只写入第一窗口，前台和指针起止样本一致 |
| `--focus-reads`、`--bounded-observe`、`--focus` | 依次 10、9、22 项通过，均无跳过 |
| SwiftPM 调试产物直接运行 `scripts/selftest.sh` | 126 项核心检查及 68 项结构化断言通过，随后 doctor 脚本要求 `build/` 内的命令对。这次不计作脚本全通过 |
| 通用构建和重跑 | 两个程序逐一核验 arm64、x86_64 和严格 ad-hoc 签名。`scripts/selftest.sh` 整套通过，含 126 项核心检查、68 项结构化断言及 MCP doctor。通用核心在本机运行 `--observation` 再过 15 项 |

复测时在本分支根目录运行。各测试的窗口都是独立样本。若使用相同机器上的共享状态，先指定临时用户目录和单独的套接字，避免影响日常会话。

```sh
swift test --jobs 5
XYZLCU_ADHOC=1 XYZLCU_SIGN_IDENTITY=- bash build.sh
(
  set -eu
  sandbox_home="$(mktemp -d)"
  export HOME="$sandbox_home" CFFIXED_USER_HOME="$sandbox_home"
  export XYZLCU_SOCKET="$sandbox_home/check.sock" XYZLCU_DAEMON=0 XYZLCU_AUTOSTART=0
  unset XYZLCU_SESSION XYZLCU_LANE XYZLCU_CORE
  bash scripts/selftest.sh
  for suite in observation focus-reads bounded-observe focus; do
    python3 -B scripts/identity_integration_test.py build/xyzlcu-core "--$suite"
  done
  printf 'Inspect disposable test data in %s\n' "$sandbox_home"
)
```

没有在 Intel 真机、macOS 13 设备、生产站点或其他 Mac 上验收。单次读取超时无法中断正在执行的同步 AX 调用。分支未安装、未公证、未发布。恢复可回到原有构建和新会话，不迁移配置或持久化编号。

<a id="delta"></a>
## 2. 连续观察只传变化的行和控件

同一专注窗口、同一个 MCP 进程或常驻核心内，先请求 `observe --delta`，后续用 `observe --delta --since TOKEN`。也可以始终附加 `--guard-refs`。MCP 第一次传 `{"delta":true,"guard_refs":true}`，第二次再传 `since` 字段，值为上一条完整响应或已还原补丁的 `snapshot`。默认 `observe` 和 `--snapshot` 仍能独立使用，旧快照不能充当增量基准。

| `delta.mode` | 调用方处理 |
| --- | --- |
| `full` | 使用新 `summary` 和 `elements` 覆盖旧视图。首次读取、同批基准缺失、通道或范围变化、补丁过大或不节省输出时走此路径 |
| `patch` | 先确认本地完整视图的 `snapshot` 与 `delta.base` 一致。将旧摘要按 LF 拆行，空摘要为空数组。分别从后往前应用 `delta.lines` 与 `delta.elements`，每项从旧数组的零基 `at` 删除 `remove` 项并放入 `insert`。检查 `delta.lineCount` 与顶层 `count`。受保护编号一律用 `delta.refs` 整批替换，其他元数据全部来自新响应 |
| `unavailable` | 观察不完整。丢弃本地视图，无可用编号、比较令牌或“不变”结论。下一次直接完整读取。协议错误、执行失败或还原不匹配时也要放弃旧副本 |

[Python 还原示例](../../scripts/observation_delta.py) 的 `apply_observation_delta(before, response)` 首次传 `None`，后续传上次返回的字典。捕获 `ValueError` 后重新完整读取，不能自动重放动作。例程只处理内存中的 JSON，不读写应用。

- 每个执行进程只保留最近一份可比较基准，最多 300 行、300 个控件。基准保存摘要散列、范围和编号批次信息。原有 AX 编号缓存仍持有当前控件。摘要和补丁中可能包含字段值，不应持久化或写进公共日志。
- 会话、进程启动标识、窗口、通道、行数上限和编号模式参与比较。补丁合计最多 12 处，补丁本身及编码后的候选响应均限制在 16 KiB 内，且仅在比完整响应小时采用。超过限制返回完整视图，完整视图不受 16 KiB 补丁上限约束。
- `unchanged=true` 只比较这个范围内导出的窗口名、摘要行与控件投影。不证明应用内数据、前台状态或远端结果未变。通常每次仍需遍历目标 AX 树，节省的是输出量。一次性本地核心、跨进程旧基准和不包含这些实现的已安装守护进程均不适合本用法。

### 第二批验收

| 检查 | 本机实际结果 |
| --- | --- |
| `swift test --jobs 5` | 607 项通过。覆盖 3969 对含重复行的小数组、边界、碎片上限、组合字符字节和错误替换区间 |
| `python3 -B scripts/observation_delta_test.py` | 4 项通过。覆盖顺序、跨窗口、重叠、越界、旧批次和残缺编号 |
| 调试命令对 `--observation` | 20 项通过，无跳过。C 客户端在独立套接字读两次再预览，另一个 MCP 进程无法消费该编号。用另一进程完整读取核对变化后的摘要、控件和快照 |
| 原生样本 | 同一自建窗口最后一轮 MCP 完整响应 4352 字节，无投影变化 1442 字节，两处相隔的编辑 2360 字节。首轮通过时为 4350、1440、2358 字节。仅作样本，进程号、控件数和内容均会影响大小 |
| 回归 | `--focus-reads` 10 项、`--bounded-observe` 9 项通过。专注窗口 20 项通过，因无法观察未遮挡边框跳过 1 项。默认身份检查 22 项通过，严格身份提供程序缺失的 4 项保持跳过 |

首次对照另一 MCP 进程出现 1 次失败。两份完整视图内容相同，提供程序报告的遍历数分别为 14 和 15。增量令牌已排除遍历计数，保留最新 `visited` 诊断字段。修改后两进程相互核验通过，原有普通快照算法未改。

<a id="labels"></a>
## 3. 只看控件，给同名项目加提示

专注窗口里 `observe --guard-refs --delta --controls-only --hints` 对应 MCP `observe` 参数 `{"guard_refs":true,"delta":true,"controls_only":true,"hints":true}`。四个选项相互独立。普通观察行为保留。

- `controls_only` 在遍历每个节点前从属性清单移除 AXValue，静态文本不进入摘要。只依靠字段值才能辨认的行可能不在输出中。应用名、窗口名、标题、描述和辅助功能标识仍可能含敏感文字。此选项不能隐去其中所有内容。只改字段值时可能得到 `unchanged=true`。核验写入需专门读回目标。
- `hints` 依据 [agent-browser v0.43.0](https://github.com/vercel-labs/agent-browser/releases/tag/v0.43.0) 的同名、无名控件提示思路。仅分析本轮已显示的名称和位置。标题去掉首尾空白、合并连续空白后，有重复则附加 `hint.reason=duplicate_title`，无名项按角色分组给 `empty_title`。例如 `{"reason":"duplicate_title","matches":2,"ordinal":1,"region":"bottom-left"}`。序号按观察返回顺序从 1 起算。位置按控件中心在窗口内的九宫格计算，无法确认时省略。不会把窗口外文本、父行或其他字段值加进提示。
- 两个开关都参与快照和增量比较。截断或部分读取不发布提示、可用编号或比较令牌。提示只帮助人或代理比较控件。多个项目可能在同一区域，不能据此认定目标唯一。

### 第三批验收

本机调试构建通过 611 项 Swift 测试，4 项 Python 还原测试通过。`--observation` 24 项、`--focus-reads` 10 项、`--press-capability` 9 项通过。前一轮 `--focus` 22 项全部通过，包含第二批曾被遮挡的边框检查。`--bounded-observe` 9 项通过。以上各轮无跳过。

自建 AppKit 输入框覆写 [accessibilityValue()](https://developer.apple.com/documentation/appkit/nsaccessibilitystatictext/accessibilityvalue()) 统计提供程序读取次数。首次测试夹具编译曾使用过宽的返回类型，按本机 SDK 的 NSTextField 签名改为 `String?` 后重新编译通过。普通观察使计数为 1，只看控件、受保护预览、两次重名变化观察、命令行提示读取和截断读取均未增加该计数。修改字段值后，还原结果不含新文字，增量令牌不变。两个同名按钮都有提示，改名其中一个后两个提示都消失。本证据限于测试输入框和上述读路径，实际写入和专用的值核验会访问目标字段。

<a id="after"></a>
## 4. 操作后读同一个窗口

借鉴 [agent-browser v0.45.1 的操作后差异](https://github.com/vercel-labs/agent-browser/releases/tag/v0.45.1)，按现有专注窗口、进程及会话限制实现。用户未选择时，`act` 不会额外读取整个窗口。

1. 在已确认的专注窗口中，调用 MCP `observe`，传 `{"guard_refs":true,"delta":true,"controls_only":true,"hints":true}`。获得完整的比较基准和控件编号。希望连字段值也一并读回时才移除 `controls_only`。
2. 在同一进程中，对同一个已复核目标调用一次 `act`，传完整的 `ref`、`"action":"press"`、`"observe":true`。如需替换普通文本框，改用 `"action":"set_text"` 并明确提供非空 `text`。命令行对应 `act --ref "$ref" --action press --observe` 和 `act --ref "$ref" --action set_text --observe -- "$value"`。这些是两种独立操作。不要为了获得回读重复发送。
3. 将 `postObservation` 按[增量协议](#delta)单独处理。按新编号复核实际结果。原窗口或会话失效、命令超时、读不完整时会拒绝新的可用编号。检查失败后重新发起只读观察。未提供基准时 `OBSERVATION_BASE_REQUIRED` 在派发前拒绝。

| 字段 | 解释 |
| --- | --- |
| `dispatched` | 是否发送原生动作。受保护字段的值原本就逐 UTF-16 单元一致时为 `false`，无 setter。一次写入尝试仍会作废原编号 |
| `providerStatus` / `providerAccepted` | AX 按下或写入的原始返回码及是否报告接受。超时或失败可能发生在应用已作出更改之后 |
| `verified` / `verificationScope` | 复核原控件的角色、范围、PID 和窗口。受保护编号还核对完整标签。按下后按钮改名，可得到 `verified=false` 和一份可供检查的新窗口内容 |
| `fieldVerification` | 受保护的整字段替换会重用直接 AXValue 写入。实际写入后要求连续三次精确读回。`exact_utf16_noop` 表示写前已一致，`exact_utf16_stable` 表示写后符合该短期采样规则 |
| `businessEffectVerified` / `retrySafe` | 均为 `false`。提交、持久化等实际结果需独立核实 |
| `postObservation` | 只在显式要求时附加。复用原调用的截止时间、窗口、范围和选择的字段。此时如果原先允许显示正文，补丁或完整回读可能出现正文 |

受保护按下只调用明确启用并提供 AXPress 的原控件，受保护写入只接受普通可写字段。没有祖先、邻近元素、键盘、焦点切换、剪贴板或选区写入兜底。原 `#N` 仍使用现有路由。命名会话保留原命令白名单。未改变旧客户端的二进制或发布版本。

### 第四批验收

调试构建通过 614 项 Swift 测试，覆盖值缺失、重复选项、错误动词、字面参数与默认动作。`--observation` 30 项、`--command-deadline` 6 项、`--press-capability` 9 项、`--named-ax-text` 8 项通过，无跳过。真实夹具还核对了原值不重写、中文及表情、以 `--observe --lane` 开头的字面内容、改名后的目标状态与窗口内容、读取上限和另一窗口不变。

首次延迟按钮检查在完成 26 项后失败。独立状态文件证明点击计数从 2 增到 3，C 客户端却只收到命令超时代码。未再次操作该目标。修复后在新夹具中让处理函数阻塞 850 ms，命令预算 400 ms。实际收到退出码 75、`COMMAND_DEADLINE_EXPIRED`、`dispatched=true`、`providerStatus=0`、`providerAccepted=true` 和不可用的后续观察。独立计数仅增加 1。下一次完整只读检查未复用旧基准。同步 AX 调用仍无法被这个预算中断，连接中断也仍可能拿不到回执。

第四批通用构建已核对两个程序各自的 arm64、x86_64 切片和严格 ad-hoc 签名。`scripts/selftest.sh` 通过 126 项核心检查、68 项结构化身份断言和 MCP doctor。通用核心在 Apple Silicon 上再过 `--observation` 30 项，无跳过。构建产物只放在本分支的构建目录。

第四批通用核心的附加回归中，`--focus-reads` 10 项、`--bounded-observe` 9 项、`--command-deadline` 6 项通过。`--focus` 20 项通过，边框受遮挡跳过 1 项。该轮不能替代独立的边框几何实测。

<a id="check"></a>
## 5. 核对普通文本框，不返回正文

[Peekaboo v4.11.1](https://github.com/openclaw/Peekaboo/releases/tag/v4.11.1) 把文本确认绑定到确切窗口。本分支保留一次派发的约束，另外提供独立的只读核验，适合写完后或者连接出现不确定结果时检查当前状态。

先在正确的专注窗口获取新的受保护编号。以下只读示例假设变量 `ref` 来自已核对的普通文本框。

```sh
xyzlcu value --ref "$ref" --equals -- "预期文字"
```

对应 MCP 工具 `verify_text` 只接收两个字段。将 `ref` 设为完整编号，`expected` 设为预期的整个字符串，可以是空串。例程会按原有只读 `value` 路径检查同一窗口和同一对象。命名会话继续使用自己的 MCP 进程与绑定。不会切换焦点、设置选区、发出键盘事件、读取剪贴板或写值。

| 返回情况 | 含义 |
| --- | --- |
| `status=matched` | 三个样本均与预期逐 UTF-16 单元一致。包括换行、空白和组合字符 |
| `status=different` | 三次均读到同一个不同的字符串。不要据此补写或再次执行上个动作 |
| `status=unstable` | 采样中字段发生变化，即使首尾都相同也不能通过 |
| 明确错误 | 编号过期、安全输入框、目标改变、不可用、超出预算或命令超时。不能把未读到值当作空串 |

相邻采样间请求等待 25 ms，共用原有截止时间。单个字符串最多 65536 个 UTF-16 单元，拒绝内嵌 NUL。回执不含实际值、预期值、长度、摘要散列或差异位置。比较和受保护写入的批次标题省略参数。调用方本身仍会接触预期字符串，命令行参数也可能被终端历史或系统进程工具看到。请勿传入凭据，勿用来探测秘密。即使匹配，也无法证明远端持久化、谁修改了字段或是否应该重试。

### 第五批验收

- `swift test --jobs 5` 通过 620 项。调试核心自检通过 127 项，C 客户端和 MCP 协议检查通过，含 68 项身份断言。单独的 doctor 检查使用先前构建的通用命令对。
- `--observation` 36 项通过，包含普通和命名 MCP 进程、C 客户端及批处理。自建文本框每次成功比较恰好读取了 3 次。正常、稳定不符和读到一半回退三次比较共读取 9 次。遇到缺值后只增加了 1 次读取。空串、多语言组合字符、跨会话交换编号、错误参数和真实 NSSecureTextField 拒绝均已覆盖。
- `--focus-reads` 10 项、`--isolated-wait-text` 15 项、`--named-ax-text` 8 项通过，无跳过。隔离读取的命令白名单未放宽。含缓存编号的比较需要原进程。

<a id="menu"></a>
## 6. 菜单项的精确匹配、只读检查和勾选回读

[Peekaboo 的 12 月 24 日提交](https://github.com/openclaw/Peekaboo/commit/07724d8e054e118fa89fa6eb898a90a34ea3fad4)涉及相邻省略号标题，[v4.11.1](https://github.com/openclaw/Peekaboo/releases/tag/v4.11.1)涉及禁用项和菜单标记。这个分支保留旧路径对歧义的拒绝行为，新增可选的逐级字节匹配。依据 Apple 提供的 [AXEnabled](https://developer.apple.com/documentation/applicationservices/kaxenabledattribute) 与 [AXMenuItemMarkChar](https://developer.apple.com/documentation/applicationservices/kaxmenuitemmarkcharattribute) 读取原生菜单，不增加权限。

```sh
.build/debug/xyzlcu-core menu --pid "$PID" '文件>打开…' --exact --inspect
```

- 用实际 PID 和完整菜单标题。也可传唯一准确的应用名或 bundle ID。应用级菜单仍受原有准入限制。在专注窗口、后台、锁定、强制、切窗或激活模式下不能用 `--inspect`。这个示例只查可用性和标记，不激活应用、不打开菜单、不改变主窗口。
- `--exact` 按每一级候选的 UTF-8 字节比较，保留大小写、空格、组合字符、“…”和“...”。`>` 与 `|` 仍是层级和候选分隔符。不指定时沿用忽略大小写及尾部省略号的规则。两种模式都拒绝重复匹配、空层、空候选、控制字符和过大输入。精确与只读查询找不到标题时不返回相邻菜单项。
- 不带 `--inspect` 的 `menu` 是实际操作。派发前检查应用启动标识、每一级的原 AX 对象、角色、标题和最终项的可用性。普通及锁定路径遇到禁用或不可确认的可用状态均拒绝按下。显式切窗或激活可能已经发生。
- `providerAccepted` 记录 AX 的返回值，`markBefore`、`markAfter` 和 `markObservation` 记录对同一对象的局部观察。先前标记可读且间隔 25 毫秒的两次后续样本一致并与原值不同，才会报告 `verified=true` 和 `verificationScope=menu_mark`。无标记与不支持该属性分开报告。不可读、短时变化、无变化都不能作为重试理由。窗口指纹在 `windowObservation` 中独立报告。
- 即使标记改变，也要到应用内另行确认保存、打开或其他业务结果。菜单可能在复核和按下的间隙重建，应用也可能稍后撤回状态。超时不会取消已发送的动作。

### 第六批验收

`swift test --jobs 5` 625 项通过。用独立环境在本机运行 `python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --bounded-legacy-menu`。首轮 14 项通过，最后的宽菜单用例在按 PID 获取应用时失败。夹具仍能确认正常退出，计数为 6，实际原因未确定。改为一次选定应用并持续核对进程身份。全新夹具先过 17 项，再加入找不到目标时不回显其他标题的测试，最终 18 项通过，无跳过。测试窗口未成为前台，禁用项的计数未变，两个相近标题分别只触发一次。双向勾选与独立 AppKit 状态一致，延迟回调在 400 毫秒预算后仍有一次实际效果，命令保留派发证据并返回 75。

本轮还运行了 `--bounded-legacy-ax` 8 项、`--command-deadline` 6 项和 `--observation` 36 项，均通过。禁用 Python 断言后，菜单验收会在启动夹具前拒绝执行。未在其他应用的实际“打开”或“保存”操作上测试。

<a id="shortcut"></a>
## 7. 只读查询菜单快捷键，拒绝后续子菜单中的冲突

应用菜单中，同一个快捷键可能出现多次。沿用[第六批](#menu)的启用状态和身份检查，再核对 Apple 的 [AXMenuItemCmdChar](https://developer.apple.com/documentation/applicationservices/kaxmenuitemcmdcharattribute)、[AXMenuItemCmdModifiers](https://developer.apple.com/documentation/applicationservices/kaxmenuitemcmdmodifiersattribute) 及本机 SDK 的 `AXAttributeConstants.h`。只查系统无障碍接口能够提供的原生菜单树。

```sh
.build/debug/xyzlcu-core menu --pid "$PID" --inspect --shortcut cmd+s
```

- 查询一个组合键，必须包含一个主键，不接受重复修饰键、空片段、Fn、多个组合或混用 `--exact`。查询返回 `inspected`、`enabledKnown`、`enabled`（若已知）与 `mark`。不会打开菜单、激活应用、设主窗口、按下或发送键盘事件。命令仍受应用级菜单的范围限制。
- 只有在所有已访问的必需数组完整、预算内、唯一匹配且明确可用时，才能经菜单路线按下。计入每个实际读取的子项，单组最多 2,048 个，合计上限 6,000，路径总长上限 8,192 字节。相同快捷键匹配多个项目时先拒绝，即使其中一个禁用。修饰键掩码为 0 表示只按 Command，属性缺失无法得出这个结论。
- `key --via menu` 及自动模式实际进入菜单路线时，派发前再次检查原菜单路径、进程身份、快捷键和可用状态。不能确认范围、收到禁用或歧义结果、读取不完整、或菜单按下已尝试时均不会改发 PID 按键。没有匹配项时，原有自动模式仍可按自身规则选择其他路线。显式键盘事件路线和应用私有快捷键不属于本次遍历。
- 这次检查不锁住应用内部菜单。应用可能替换命令或隐藏绑定。多键序列也没有事务回滚。每个键的实际效果需要独立核对。

### 第七批验收

`swift test --jobs 5` 628 项通过，含 16 种修饰键掩码交叉组合、缺失数据、物理键码和字形。首次扩展快捷键夹具时 20 项通过，1 项失败。测试要求两个可用的 ⌘9 都存在。额外两次独立只读探查发现，AppKit 的第二项 `keyEquivalent` 为空，AX 也没有报告这项的键。此时未按下 ⌘9。测试改为先取应用实际保留的绑定。在这台机器上，⌘7 确实有两个绑定，其中一个禁用，两个 ⌘9 均可用的情形未获原生验证。

全新夹具的 `--bounded-legacy-menu` 共 25 项通过，未跳过。⌘7 和 ⇧⌘7 触发各自回调，禁用项、后续子菜单同键冲突、命中后出现的 2,100 项子树在显式菜单和模拟键盘异常的自动模式下均被拒绝，夹具本地键盘事件计数为零。`--bounded-legacy-ax` 8 项、`--command-deadline` 6 项通过。`--focus` 20 项通过，前台遮挡使边框几何观测跳过 1 项。

### 第七批通用构建复核

源码 `04f01ed7b024431d2a1dc0bbdf75150701ce5c1e`。只在分支工作目录构建。逐个用 `lipo -verify_arch` 核对两个程序的 arm64、x86_64 架构，`codesign --verify --strict` 验证本地 ad-hoc 签名。`scripts/selftest.sh` 的 127 项核心检查、68 项结构化断言及 MCP doctor 通过。在 Apple Silicon 本机用该通用核心复测 25 项菜单、36 项观察、8 项传统 AX、6 项截止时间、10 项专注读取，均通过，无跳过。未在 Intel 硬件或 macOS 13 上运行，未改动稳定安装。

2026-12-28 17:41 UTC 复查原先的 8 个 GitHub 仓库（含 [CUA](https://github.com/trycua/cua/releases)）。公开发布标签未改变，另外核对了提交记录。后续按本项目实际入口取舍。保留现有操作上限，不因 [DeskDive 调整默认任务上限](https://github.com/lymvista/DeskDive/commit/ff36bba2665d8d3b605e8c09410cc941946aa859) 就取消本地限制。也不直接照搬 [agent-browser 的被动流程记录](https://github.com/vercel-labs/agent-browser/commit/bd448ace895740e990477d2513c9c6b78b08fc81)，避免扩大窗口内容的留存范围。

<a id="upgrade"></a>
## 8. 升级失败分类与缓存写入回执

本轮跟进了 [CUA 限制日志读取量的提交](https://github.com/trycua/cua/commit/8e4ea394d754ab6203524f0bc4481f2ac3eccb35)（12 月 28 日）和 [DeskDive 处理转义 JSON 中敏感字段的提交](https://github.com/lymvista/DeskDive/commit/f7c2e6cc49211d472f492168fc7ca2c31bbfd869)（12 月 27 日）。本项目只在用户明确请求升级后收集安装进程的结果。无需把原始消息或任意命令行参数带入菜单。

- 菜单栏应用在后台队列启动固定的 `upgrade --yes --json`。使用独立会话和私有文件描述符，退出后最多读取 64 KiB。只接受完整且字段、退出码吻合的一份错误 JSON。允许 stderr 中的同一条错误以任一顺序出现。未知、超限、重复、损坏内容降为数字退出码。经主线程展示的升级错误覆盖 12 种语言。升级日志 `~/.xyzlcu/last-upgrade.json` 仍可能含本机路径或原始错误，不能直接分享。64 KiB 只限制读取，不限制子进程写入或网络响应。
- 应用先检查目录及旧文件，协作进程通过非阻塞文件锁防止重复启动。新文件以私有权限暂存，启动失败保留旧日志。已启动后继续等待原进程，不以界面退出为由终止它。等待没有硬截止时间，进程不退出时监视可持续。异常退出、丢失回执或不能确认发布时，先另行核对本机安装状态。不要自动补发。
- 状态缓存按原有路径与 JSON 结构保存。macOS 上拒绝终端文件为符号链接、多硬链接、非本人普通文件或命名管道的情况。上限 1 MiB，文件权限为 `0600`，同目录写完再替换。过期的异步读取不能覆盖新结果。原子替换不提供断电持久性，也不保证多个独立写入者按发布时间排序。
- `update --check --json` 和实际升级的状态回执分别报告 `cacheWrite`。值为 `saved`（保存）、`too_large`（过大）、`failed`（写入失败）、`not_attempted`（未尝试）。检查失败时也可以成功记录错误。仍以 `ok`、`code`、`updateAvailable` 及实际安装核验判断各自结果。

### 本地复验

```sh
swift test --jobs 5
python3 -B scripts/test_upgrade_diagnostics.py --core .build/debug/xyzlcu-core
```

637 项 Swift 测试通过。9 组离线测试通过，包括真实核心读取本地 file URL、四种缓存回执、旧内容保留、完整 argv、带引号和空格的路径、竞争启动、原日志路径被替换、异常字节、两种输出顺序及 12 种本地化。监视器夹具用 Swift 6 和 warnings-as-errors 编译。第一次夹具因系统把 `/private/var` 规范为 `/var` 而拒绝，改为核对临时目录设备号、文件号、属主及权限后通过。安装程序始终用自有临时桩替代，未下载软件、更新安装或触发真实升级。

平台依据包括 Apple 的 [open](https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man2/open.2.html)、[posix_spawn](https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man2/posix_spawn.2.html)、[waitpid](https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man2/waitpid.2.html) 和 [pread](https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man2/read.2.html) 手册，另以本机 SDK 和 macOS 13 部署目标编译核对。工程为 macOS 命令行工具和 AppKit 常驻应用，无 iPad 或 UIScene 路线。本分支未新增权限，仓库未找到 `PrivacyInfo.xcprivacy`。正式分发前仍须按实际分发渠道对照 [Apple 隐私清单](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files)及[需说明理由的 API](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api)核验最终归档。

两份命令行通用程序的 arm64、x86_64 切片及本地 ad-hoc 严格签名通过。通用核心通过同一套 9 组离线测试，另通过 `scripts/selftest.sh` 的 127 项检查、68 项结构化断言和 MCP doctor。核对 `scripts/test-codex-exit.sh` 的构建部分时，Swift 6 warnings-as-errors 编译和临时签名通过，未启动会显示面板的退出用例。

对 `d8737da` 的附加复核通过。菜单栏应用用分支自有核心构建，双架构、全切片签名校验、内嵌核心逐字节比对及隔离 `--selftest` 通过。未替换 `/Applications` 中的应用。

<a id="wait"></a>
## 9. 一次请求等待专注窗口变化

参考 [agent-desktop 的等待轮询合并](https://github.com/vercel-labs/agent-desktop/commit/0ef4b7c472b829b7935cea2d1203707bd795e871) 及 [agent-browser v0.45.1 的等待后差量](https://github.com/vercel-labs/agent-browser/releases/tag/v0.45.1)。例如某个按钮触发后，弹窗需要几百毫秒才会出现。可以从上一次完整差量的 `snapshot` 或一次成功的 `postObservation.snapshot` 开始，使用同一个 MCP 进程或分支守护进程。无需重复派发按钮操作。

```sh
xyzlcu observe --delta --guard-refs --controls-only --hints
xyzlcu observe --delta --guard-refs --controls-only --hints --since "$TOKEN" --wait-change-ms 800
```

`TOKEN` 取第一次返回的 `snapshot`。MCP 的 `observe` 传 `delta=true`、`since`、`wait_change_ms` 以及相同的其他观察选项。令牌必须与当前进程保留的最近完整差量一致。进程启动标识、专注会话、窗口、lane、上限、编号方式、控件筛选和提示选项一起限定范围。跨窗口或选项变化时先重新观察，禁止用旧编号操作。

| `wait.status` | 含义 | 如何处理 |
| --- | --- | --- |
| `changed` | 本次完整投影与基准不同 | 读取完整视图或应用补丁，重新核对实际业务结果 |
| `elapsed` | 到采样窗口结束，完整样本都与基准一致 | 换用最新编号。两次采样之间可能有变化 |
| `incomplete` | 读取不全或超限，不能生成比较结果 | 无可用编号及令牌，丢弃视图 |
| `sample_limit` | 达到 26 次保护上限 | 停止等待，不能由此推断时间已到 |

`wait` 还给出 `samples`、`requestedMs` 和 `elapsedMs`。只接受 1 至 2000 毫秒的整数，立即采样，在读完后最多暂停 80 毫秒再采样，含到期后的最后一次检查。同步 AX 调用及系统调度可能延长实际耗时。外层命令的截止检查优先，超时以原有代码 75 拒绝发布。专注变化时丢弃中途采样。仅比较所选范围，`--controls-only` 会忽略字段值变化。无常驻监听，不保存历史窗口内容，不创建额外写入或授权。

### 第九批验收

- `swift test --jobs 5` 641 项通过，含时钟回退、整数边界、最后一次暂停时长、异常读取和采样上限。核心自测为 131 项。补丁还原器 `python3 -B scripts/observation_delta_test.py` 4 项通过。用关闭断言的 Python 启动专注读取验收时，程序在创建夹具之前按预期拒绝。
- `scripts/identity_integration_test.py` 首次 `--observation` 为 40 通过、1 失败。后续单次查询版有一轮为 28 通过、1 失败。两次都是只读观察时应用身份不可用，原测试进程仍能报告状态及响应退出。独立观测的按钮回调计数分别为 4 和 1，均为预期数，未重放。
- 排查时用全新后台夹具，在两个临时诊断进程中分别采样 2,400 次。两次各有 1 次 [按 PID 查询](https://developer.apple.com/documentation/appkit/nsrunningapplication/init%28processidentifier%3A%29) 返回空，此时进程仍存活，[运行应用列表](https://developer.apple.com/documentation/appkit/nsworkspace/runningapplications)中有且只有一行与 PID 和应用标识一致。这是本机观察，不能确定系统内部原因。最初临时脚本要求只读响应必须含动作统计字段，修正这一测试前提后完成采样。
- 改为复用本次目标检查获得的进程对象。仅当该对象为空时取一次系统应用列表，要求 PID 唯一、原有 bundle ID 相符、进程未终止，并复核原进程出生标识、会话、窗口归属和 AX 窗口。矛盾直接拒绝。无按名称重选、前台窗口替代或动作补发。通过注入空、重复和矛盾输入验证各分支。修改前后各执行 330 次完整只读观察，均通过。两次诊断的中位耗时为 14.00 毫秒和 11.28 毫秒，不能据此推断普遍性能差异。
- 最终调试核心运行 `--observation` 42 项、`--focus-reads` 11 项、`--bounded-observe` 9 项、`--command-deadline` 6 项通过，均未跳过。180 毫秒窗口实测 3 次采样、205 毫秒。延迟编辑在 5 次采样、409 毫秒后被发现。另一个受控客户端在首轮读取开始后切换窗口时，未输出原窗口内容、快照和编号。外层 350 毫秒命令预算中止了 2 秒等待。

用两个新的后台夹具再次运行 42 项观察测试，另用独立夹具复测 11 项专注读取，均通过且无跳过。以上只覆盖本机受控样本。

<a id="ocr"></a>
## 10. 窗口中查短语，保留每个同名结果

[computer-use-mcp v8.0.1](https://github.com/zavora-ai/computer-use-mcp/releases/tag/v8.0.1) 记录了 macOS 上文字可能被拆成单词的现象，也强调了从 MCP 客户端检验接口。这里在现有 [Vision 识别请求](https://developer.apple.com/documentation/vision/vnrecognizetextrequest) 上加了可选的只读短语查询。旧的 `ocr` 默认仍返回逐块结果。`locate` 和点击路径不使用合并框。

在已获录屏权限、归自己控制的测试窗口上运行。设置 `WINDOW_ID` 为核实过的窗口编号，不要用其他进程的窗口试验。

```sh
.build/debug/xyzlcu-core ocr --private --window-id "${WINDOW_ID:?}" --join-lines --query '另存为'
.build/debug/xyzlcu-core ocr --private --window-id "${WINDOW_ID:?}" --join-lines --lang en-US --fast --query 'Save As'
```

MCP 工具名为 `ocr`，对应字段是 `private`、`window_id`、`join_lines`、`lang`、`fast`、`query` 和 `min_confidence`。可加 `region` 限定识别区域，坐标单位为窗口左上角起算的点。窗口截图仅用于本机处理，返回的文字及查询词仍可能敏感。查询时只输出匹配项。参数类型、范围或选择器互相矛盾会拒绝。

- `xyzlcu-vision-lines-v1` 的 `sourceCount` 是过滤前识别块数。每个结果里的 `sourceIndices` 是本次完整 Vision 样本中的零起点下标，不能跨截图复用。`pid` 指窗口所属应用，`captureExecutorPID` 指本次截图的执行进程，只供对照。PID 可能复用。
- 使用同排、间距、双向最近邻和首块基线判断。低置信度块仍隔开左右单词。相互重叠、邻居不唯一或不支持的书写方向保持分开。按中日韩汉字、假名和部分标点决定是否留空格。合并框同时给出窗口和全局坐标，置信度取最小值。相邻控件仍可能误合并，复杂排版、竖排及双向文字没有阅读顺序保证。
- 默认最低置信度 0.30。超过 256 个来源、原文超过 65,536 个 UTF-8 字节、缺少候选或几何信息不完整时，返回 `OCR_LINES_INCOMPLETE`，不在截断前缀中查找。`--join-lines` 和 `--fast` 要求查询为单行，最多 4,096 字节。`--contains` 必须同时给出查询。沿用原有大小写和重音匹配规则。重复命中不会取第一个，零命中只表示这个样本里没有匹配项。
- 默认保留准确模式。可选 [快速模式](https://developer.apple.com/documentation/vision/vnrequesttextrecognitionlevel/fast) 按本机请求的 [语言列表](https://developer.apple.com/documentation/vision/vnrecognizetextrequest/supportedrecognitionlanguages%28%29) 核对显式标签，1 到 64 个，总长不超过 2,048 字节。只要一项不支持就拒绝。测试机快速模式报告英语、法语、意大利语、德语、西班牙语和葡萄牙语的六个区域标签，未列出简体中文。中文请保留默认模式。语言和耗时只代表本机观察。
- 新选项复核进程出生信息、窗口、权限和边界，使用本次重新枚举的 [单窗口过滤器](https://developer.apple.com/documentation/screencapturekit/sccontentfilter/init%28desktopindependentwindow%3A%29)。沿用 macOS 13 的 [SCStream](https://developer.apple.com/documentation/screencapturekit/scstream) 单帧路径及 macOS 14 起的 [SCScreenshotManager](https://developer.apple.com/documentation/screencapturekit/scscreenshotmanager)。macOS 14.2 起显式排除 [子窗口](https://developer.apple.com/documentation/screencapturekit/scstreamconfiguration/includechildwindows)。仅在当前本机系统跑过实际窗口，未在 13、14 或 Intel Mac 上验证。

### 回归与复现

```sh
swift test --jobs 5
bash scripts/test-vision.sh
bash scripts/test-vision.sh --fast
bash scripts/test-vision.sh --extended
python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --ocr-lines
python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --ocr-lines-shared
```

- Swift 调试版 653 项通过，含 12 项新用例。合并算法覆盖拆词、同名、中文标点、错行、低置信度、超限和坐标转换。两个内存裁片分别经真实 Vision 识别出 HELLO 和 VISION，合并得到 HELLO VISION。1 毫秒识别预算与模拟慢截图均按预期拒绝。
- 准确模式最初两次超过既有的 10 秒普通样图预算，另一次真实窗口识别约 41.69 秒。有一轮并行诊断出现 `e5rtError`，没有据此认定因果关系。临时指定 CPU 后仍观察到模型编译栈，丢弃该方案。仅供诊断的 `--extended` 把普通和分片两项测试预算分别设为 120 秒，实测 1,859 和 55 毫秒。随后按原 10 秒预算复测通过，普通图 146 毫秒、分片 61 毫秒。快速模式为 92 和 16 毫秒。保留生产预算和失败记录。
- 原生夹具 `--ocr-lines` 先用独立 CLI，再用持续连接的 MCP。16 项通过、1 项跳过。`--ocr-lines-shared` 启动测试专用守护进程，CLI 和 MCP 都报告与夹具一致的截图进程号。交替读取 17 项通过、1 项跳过。首次验证脚本想从 MCP 读取内部状态，接口正确拒绝，改用公开的结果字段及 CLI 查询。真实窗口内的两处 Save As 都可查到，Open 和 Cancel 跨列查不到，框的位置和转换同 AppKit 一致。两种测试都跳过了自然拆词一项，因系统直接输出两个完整短语。内存分片证据与窗口自然拆词分开计。
- 额外复现 `python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --ocr-lines-contention` 会让已截图的独立 MCP 保持连接，再从禁用守护进程的另一个 CLI 截图。本机 12 通过、1 跳过、1 失败，失败为 `OCR_CAPTURE_FAILED`，捕获阶段超时。早先多轮也遇到同一问题。独立 CLI 连续四次、单个 MCP 连续四次及测试连接正常结束后新 CLI 分别成功。仅保留空闲连接、未进行截图时也能成功。
- 单独试过回收临时对象、跳过列表缓存和改用单帧流。单帧两个 MCP 首轮通过，复测有超时和 [连接中断](https://developer.apple.com/documentation/screencapturekit/scstreamerror/code/failedapplicationconnectioninterrupted)，另一次停止流返回 -3808。未采用实验性切换。不能从这些样本推断系统内部原因。多客户端优先复用一个已获授权的截图进程。不要关闭他人的服务、重试超时操作或切到全屏截图。

通用构建复测通过。两个可执行文件分别核对 arm64、x86_64 切片和本地临时签名。131 项核心自检、68 项身份与传输断言及 MCP 诊断通过。两组窗口 OCR 同样为 16 和 17 通过、各 1 跳过。另有观察 42 项、专注读取 11 项、受限观察 9 项、命令截止时间 6 项通过。未安装，未签发正式版本。

<a id="mcp"></a>
## 11. 让 MCP 客户端直接校验只读结果

[computer-use-mcp v8.0.1](https://github.com/zavora-ai/computer-use-mcp/releases/tag/v8.0.1) 记录了结果和声明不一致导致客户端拒收的问题。本分支遵循 [MCP 2025-06-18 工具规范](https://modelcontextprotocol.io/specification/2025-06-18/server/tools) 和 [版本协商规则](https://modelcontextprotocol.io/specification/2025-06-18/basic/lifecycle)。只给两种小型只读结果增加结构化副本，避免把整棵观察树、截图或动作输出重复发送。

| 连接实际采用的协议 | 工具目录及调用结果 |
| --- | --- |
| 尚未初始化、`2024-11-05`、`2025-03-26` | 保留原有文本 |
| `2025-06-18` | `focus_status` 和 `verify_text` 在 `tools/list` 中声明 `outputSchema`，成功时 `structuredContent` 与原文本中的 JSON 相同 |
| 测试客户端请求 `2025-11-25` | 服务端协商为 `2025-06-18`。不能据此宣称支持更新的协议 |

1. 客户端先检查 JSON-RPC 的 `error` 和工具的 `isError`。提供的 `arguments` 必须为对象，不能把数组、字符串或空值当成省略参数。错误码 `-32602` 发生在调用工具前。
2. `focus_status` 仍区分未绑定、选择失败和已绑定但不可用。`verify_text` 保留 `matched`、`different` 和 `unstable`。即使客户端校验成功，也要看 `available` 或 `verified`。比较结果不含实际值和预期值。
3. 对上述两个工具，超过 256 KiB 的原始成功文本、混合内容、缺字段、类型不符、额外未声明字段或比较状态矛盾返回 `MCP_INVALID_READ_RESULT`，不转发可疑正文。工具错误保留原错误，不附成功对象，不补发原操作。现有命名会话工具范围不变。

### 复现

标准库测试不依赖第三方 SDK。脚本只启动隔离的本机进程，不申请权限。原生观察脚本使用自有后台夹具并需已有辅助功能授权。

```sh
swift test --jobs 5
python3 -B scripts/mcp_read_contract_test.py .build/debug/xyzlcu-core
python3 -B scripts/mcp_line_framing_test.py .build/debug/xyzlcu-core
python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --observation
```

另用 [官方 TypeScript SDK 的两个发行系列](https://github.com/modelcontextprotocol/typescript-sdk) 做可选验收。测试所用的本地目录和包独立于产品。若已有对应版本，把 `XYZLCU_MCP_SDK_TEST_ROOT` 指向含有 `node_modules` 的独立测试项目即可。下面的例子创建临时项目，不运行包安装脚本。测试完成后可移除该临时项目。

```sh
SDK_ROOT="$(mktemp -d)"
printf '%s\n' '{"name":"xyzlcu-client-checks","private":true}' > "$SDK_ROOT/package.json"
npm install --prefix "$SDK_ROOT" --ignore-scripts --no-audit --no-fund --bin-links=false --save-exact \
  @modelcontextprotocol/sdk@1.32.3 @modelcontextprotocol/client@2.6.0 ajv@8.21.0 zod@4.6.7
XYZLCU_MCP_SDK_TEST_ROOT="$SDK_ROOT" python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --mcp-sdk
```

### 本机实测

- 修改前，用 Node.js 24.22.3 和这两代客户端连接，默认目录各有 45 个工具，输入声明均能用 Ajv 严格模式编译。`focus_status` 只有文本。
- 修改后，Swift 调试版 660 项通过。标准库测试在默认和命名会话共 10 条连接中核对 168 个回复。另测了 1,000 次有序 ping、恰好达到输入上限、超限后恢复、无效编码和未结束请求。
- SDK 夹具 9 项通过、无跳过。两代客户端各检查 45 个默认工具及 28 个命名工具的输入声明，均只看到 2 个输出声明。核对未绑定、已绑定、普通文本相等和不等、错误结果及连接释放。SDK 调用之外，观察夹具 42 项通过，包含瞬时回滚导致的 `unstable` 和失败时不附结构化数据。测试未在第三方生产宿主上执行，也未实现 [2026-07-28 的新式连接](https://modelcontextprotocol.io/specification/2026-07-28/basic/lifecycle)。

通用构建的 CLI 与核心签名和两个架构切片核对通过。核心自检 131 项、身份与传输断言 68 项、MCP 诊断、168 个协议回复通过。SDK、观察、专注读取、受限观察、按下能力、命名文本、隔离等待、传统菜单和传统 AX 九组原生测试共 136 项通过，无失败或跳过。

<a id="build"></a>
## 开发版本与安装隔离

[已发布的 RC3](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.3) 是构建 47，标签指向 `517deffe4c24da2d34247a51bb51151d886f40ed`。最初沿用了分支起点的工程版本。用 `python3 -B scripts/verify_candidate_baseline.py --ref 5069c01` 复查，起点本身已有 `PreviewCommands.swift` 的变动，在已发布标识下拒绝通过。加入新功能后也会触发同一校验。以上第 1 至第 11 项的阶段性测试在更新开发标识前进行，最终构建单独复核。

- 开发版客户端、核心、MCP 及菜单统一为 `2.0.0-dev.20261229`。[CFBundleShortVersionString](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleshortversionstring) 保留数字短版本 `2.0.0`，[CFBundleVersion](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleversion) 为 `48`。该构建仅用于分支评审，未创建发布标签。正式安装仍对应 [v1.1.7](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.7)。
- 此版核心收到明确的版本不匹配回复时，只要任一方是开发构建，就跳过自动重启。保留原有本地执行和强制使用守护进程的区分。已连接却超时、损坏响应等不确定结果仍须停止，不在本地重放。通过私有模拟套接字分别核对 `0.1.0-dev.1`、`1.1.7` 和 `2.0.0-rc.3`，即使允许自动重启也不建立重启锁。未让本机已经安装的服务参与测试。旧版本的行为不受这次源码修改控制。
- 本地开发应用的离线检查只接收与签出源码一致的标识、资源和任务核心。9 项版本测试通过，包括拒绝重复键、错版本和缺失的构建号。正式发布验证脚本保持原有规则，仍会拒绝开发标识。
- 该工程是 macOS 菜单栏应用和命令行工具，不涉及 UIScene 和 iPad 窗口。应用保持 `LSUIElement`、现有辅助功能说明、签名标识和最低版本 13.0。未添加新系统授权、第三方运行时依赖或隐私清单。需在实际分发前独立审查隐私清单、Developer ID 签名、公证及其他发布条件。本机临时签名不证明发布身份。

从分支根目录核对。候选检查读取本地标签，须先有相应的完整历史和标签。所有示例都不带安装选项。

```sh
python3 -B scripts/verify_candidate_baseline.py
python3 -B scripts/verify_bundle_version_test.py
XYZLCU_SIGN_IDENTITY=- XYZLCU_ADHOC=1 bash build.sh
build/xyzlcu --client-version
XYZLCU_DAEMON=0 build/xyzlcu-core --version
python3 -B scripts/transport_deadline_test.py build/xyzlcu-core build/xyzlcu
DEST="$(mktemp -d)/review"
bash scripts/build_xyzlcu.sh "$DEST" "$PWD/build/xyzlcu-core"
python3 -B scripts/test_unified_app.py "$DEST/XYZLCU-2.0.0-dev.20261229.zip"
```

**首次开发版打包结果。** 在提交 `9dbd132` 上，26 个本地发布标签通过来源检查，没有与开发版本号相同的发布。Swift Debug 660 项、通用版命令行自测、68 项身份和传输断言、MCP doctor、168 个协议应答与 3 种版本不匹配测试通过。首次本地压缩包解出一个应用。分别验证 arm64 与 x86_64 架构、完整包及内置助手的签名完整性，解压后核心和构建核心字节相同。仅在 Apple Silicon 原生启动，隔离目录下 `--selftest`、`--selftest-unified` 通过，包括 12 种语言、菜单、预览输入与控制中心。预览只读取系统状态，未注册登录项。包内没有 `PrivacyInfo.xcprivacy`，未执行公证、安装、真实 Codex 注册、升级或 Intel 机器验证。

<a id="registration"></a>
## 12. 保护用户确认过的 Codex 配置

12 月 28 日 18:10 UTC 的 [Cua 提交](https://github.com/trycua/cua/commit/49e338265f7c86a26aff5890117efd4dbe3ab74d)把注册表的读、改、写放进同一个锁内。这次核查发现菜单栏应用原先会把注释中提及的 xyzlcu 当成注册记录。多个应用实例还能在读到同一份旧内容后互相覆盖。按 [Codex 的个人配置约定](https://developers.openai.com/codex/config-basic/)、[MCP stdio 配置](https://developers.openai.com/codex/mcp/)和 [TOML 语法](https://toml.io/en/v1.0.0)独立实现下列改动。

- 保留“注册到 Codex”的显式确认。弹窗显示经过转义的命令，确认后才访问默认用户文件 `~/.codex/config.toml`。不改项目配置、其他客户端、服务或权限。取消确认不触发写入。文件操作离开主线程，窗口关闭请求取消，提交前再检查任务和 5 秒协作式预算。已经发生的交换不能据此撤回，同步文件调用也不能保证按时中断。
- 最多读写 1 MiB。检查表名、带引号的键、点分键和多行数组。保留已有条目、禁用状态和原有字节，新增内容沿用第一种换行符。多行字符串、带转义的键、根级内联 `mcp_servers` 等复杂形式交给用户手动处理。这个检查只处理追加时的命名冲突，不替用户验证整个 TOML 或判断客户端是否加载。
- 用 [目录与文件的非阻塞锁](https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man2/flock.2.html)串行化遵循同一约定的写入者。拒绝不明归属、扩展 ACL、可被他人写入的目录或文件、软链接、硬链接和特殊文件。新建目录 0700，新建配置 0600。已有文件先保存逐字节相同的 0600 备份，沿用安全的普通权限位。发布前核对文件身份和内容，再用 [Darwin 排他创建或交换](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/man/man2/rename.2)，不支持时不做普通覆盖。
- 其他编辑器可能忽略锁。若它在最后一次检查与交换之间保存，交换后的 `config.toml` 可能已经包含新配置，外部编辑内容保留在同目录 `.xyzlcu-swap-<UUID>`。身份或回读不符时，界面提示保存未确认，不重放、强制覆盖或自动回滚。检查只证明观察时的内容，无法排除最后一次核对后的外部写入或断电。

**恢复。** 停止同时编辑，先在本地另存当前文件、`config.toml.xyzlcu-backup-<时间>-<UUID>` 和存在的同编号交换文件，保持私有。逐份比较后只删除本次新增的服务器段，或在确认没有后续改动后从备份恢复原内容。原文件不存在时没有备份，保留其他新条目。配置和备份可能包含凭据，请勿提交或粘贴。核对后可用只读诊断检查识别结果。

**实测。** 独立 Swift 6 程序在 52 个私有临时目录中完成确认后的文件步骤，包括 16 个并发进程只写入一次、3 个交换后不确定结果、取消、预算、注释、引号、禁用、链接、FIFO、目录调换和写入前后编辑。诊断核心逐字读回包含中文、引号和反斜杠的测试命令及参数。12 份语言资源通过语法检查。未点击真实注册弹窗、改动个人配置、启动外部客户端或验证其他文件系统。

```sh
python3 -B scripts/test_codex_registration.py --core build/xyzlcu-core
plutil -lint Integrations/AgentControlCenter/Resources/*/Localizable.strings
```

本批应用的首次编译因源文件仍在编辑而中止。固定输入后，Swift 6 严格编译通过，另行完成 arm64 和 x86_64 临时签名应用构建、嵌入核心逐字节核对、严格签名完整性检查，以及本机原生 `--selftest`。严格编译只运行了退出测试脚本的构建部分，未执行真实退出弹窗。

<a id="strict"></a>
## 13. 多个客户端使用同一截图进程

第 10 项的跨进程问题继续跟进。[Peekaboo 关于快照归属的说明](https://github.com/openclaw/Peekaboo/blob/dc7e3b2329086d95baf5d789b2a87b72838e0589/docs/automation.md)也指出，不同客户端的请求可能由不同进程处理。XYZLCU 过去在终端明确要求守护进程时会拒绝本地执行，但默认会话 MCP 仍可能直接在自身进程执行。同一测试目录没有服务时，变更前直接 `focus status` 退出 5，MCP `focus_status` 却返回本地的 `active=false`。

- 让多个默认客户端使用已经启动、同版本、同一路径的私有套接字，并在启动这些客户端时设置 `XYZLCU_DAEMON=1` 和 `XYZLCU_AUTOSTART=0`。先核对 `serve --status` 的版本和 PID，再核对 `ocr --join-lines` 中的 `captureExecutorPID`。命名 MCP 会话保持独立，使用自己的 `XYZLCU_SESSION` 和 `XYZLCU_DAEMON=0`，不能与 `XYZLCU_SOCKET` 混用。
- 强制共享时 MCP 初始化和工具列表仍在本地完成。工具命令没有匹配的服务时返回 `MCP_DAEMON_REQUIRED`。与独立会话或进程内身份操作冲突时返回 `MCP_DAEMON_ROUTE_CONFLICT`，不转发文件描述符。两者的退出码 5 会中断批量命令。显式隔离读取仍须遵守自己的路由和错误约定。普通模式及直接 CLI 的既有本地专用命令保留。
- Swift 和 C 对已连接但损坏或超时的回复保留 `TRANSPORT_OUTCOME_UNCERTAIN` 和退出码 75。只有完整、无重复键且版本确实不同的已知回复才算明确错版。强制模式下，明确错版也不触发替换或本地执行。新测试先证实旧 Swift 路径遇到重复版本字段会在本地运行无副作用的测试命令，修正后两端各 9 组异常回复均返回 75。包括重复键、小数代码、额外字段、尾随逗号、超长数据、转义、同版本及非法版本字符。
- 在私有模拟套接字上核对严格模式成功、缺失、错版、晚到及损坏回复。记录每条转发命令实际发送一次，错版和损坏回复均未继续到批次中的第二步。另用临时真实守护进程验证成功路径。初次测试命名冲突时错误地同时指定了独立命名与套接字，入口正确拒绝；分开后验证了对应工具级错误。660 项 Swift 调试测试、168 条协议应答、9 项 SDK、42 项观察与 15 项隔离读取检查通过。
- 另用临时源码分别测试 [macOS 26 起的截图配置](https://developer.apple.com/documentation/screencapturekit/scscreenshotconfiguration)与仅将 1.5 秒改为 10 秒的实验。两者都在独立 MCP 已截图仍连接时遇到另一 CLI 的窗口捕获超时，分别 12 通过、1 跳过、1 失败。测试窗口的计数器均为 0 且未到前台，未采取全屏截图或重放。这两种实验都没有并入源码。共享进程的调试版验证为 17 通过、1 跳过，跳过原因与第 10 项相同。强制路由不保证进程永不重启，也不解决任意独立进程同时截图的问题。

```sh
swift build --jobs 4
python3 -B scripts/transport_deadline_test.py .build/debug/xyzlcu-core .build/debug/xyzlcu
python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --ocr-lines-shared
```

通用构建复核通过。C 与 Swift 的 arm64、x86_64 切片和签名完整性、131 项核心自检、68 项身份及传输断言、MCP 诊断和 168 个应答均通过。私有套接字传输脚本和共享 OCR 也通过，共享 OCR 17 通过、自然拆词 1 跳过。第一次额外执行 `scripts/mcp_config_test.py` 时，嵌套临时目录导致套接字路径超过 `sun_path` 长度，测试服务无法启动。改用 `/tmp` 内随机私有测试目录，带空格的路径、显式核心、握手和隔离服务路由通过。产品路径校验保留。

<a id="quoted"></a>
## 14. 紧凑摘要中的一行只表示一个控件

[Playwright MCP v0.0.88，12 月 17 日](https://github.com/microsoft/playwright-mcp/releases/tag/v0.0.88)修复浏览器快照的空白标签回退和易混淆的文字表示。借鉴到本机 AX 树时，原先的简写只替换 LF，标题里的引号、回车和方向控制符仍可能改变可见行的含义。原生控件的空白标题也会挡住更合适的描述或标识。

- `observe`、增量、操作后摘要和 `ax --compact` 依次检查标题、描述和 AXIdentifier。纯空白、控制符及不可见格式字符忽略。两端保留有意义的空格，控件模式不会因此请求 AXValue。可见标签用于帮助辨认，核验时仍比较原始元数据摘要。
- 标签、值和静态文本使用单行 JSON 字符串，显示转义引号、反斜线、换行、终端控制符和 Unicode 双向控制符。普通阿拉伯文与表情保留。紧凑文本先取至多 2,048 个 UTF-8 字节的完整标量前缀，再按字段限制缩写。不按换行拆分控件，不将摘要文字当成授权。结构化数据仍可含未经显示转义的页面文字，消费方须当作不可信内容处理。
- 7 项新增单元测试覆盖多语言、组合簇和切分边界。Swift 调试版共 667 项通过。原生 AppKit 窗口中，全空白标题回退到标识，混合中文、引号、回车换行、`[999] Button` 和方向控制符的标题重建为一个控件，预览重新核对通过，控件模式下输入框 AXValue 读取数没有增加。观察 45、受限观察 9、专注读取 11 均通过。前一轮 22 项专注窗口和 Python 重建器的 4 项也通过。

```sh
swift test --jobs 2 --filter ObservationTextTests
python3 -B scripts/observation_delta_test.py
python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --observation
```

### 补充来源

12 月 28 日 19:10 UTC 复核了 5 个项目。[Playwright MCP 的 12 月 28 日提交](https://github.com/microsoft/playwright-mcp/commit/d7cfcf42503dc806f9b55816bc46caa9cd7f1092)更新浏览器依赖，本次采用上方已发布的快照行为。[mirasim 的会话说明](https://github.com/mirasim-ai/computer-use/commit/953ac797d1f947c91aea636e7d68d0a9b02b7552)强调持久连接，与第 13 项的进程选择问题相关。[Screenpipe 的授权检查](https://github.com/screenpipe/screenpipe/commit/b49ba7455b4846de82d8408c98712e8f1c7c1e05)涉及持续采集，XYZLCU 保留按需单窗口捕获和权限复查。[Canopy 的菜单与权限面板](https://github.com/WilShi/canopy/commit/7543b497a737d7f74063a5969e73863e209e77cc)和 [OpenSkydive 的语音测试音量](https://github.com/Mars-CRM-Agent/OpenSkydive/commit/23c3673dcd3903d57e728a0f38ae488f47589031)未移植。此次没有改动麦克风、音量、系统权限或浏览器扩展。

<a id="schema"></a>
## 15. 客户端可以合法选择表格第一行

[DeskDive 12 月 28 日 19:18 UTC 的工具声明修订](https://github.com/lymvista/DeskDive/commit/745aa984b314e6734fe03a68f6350032ffde3b39)把形状限制同步到参数声明。对照 XYZLCU 实际发送的 [MCP 工具目录](https://modelcontextprotocol.io/specification/2025-06-18/server/tools)发现，通用正整数声明把 `table_rows.row_offset`、`select_index` 的下限都写成了 1。实现和原生表格从 0 开始，严格客户端可能直接拦住首行请求。

- 两个索引下限均改为 0，每页 1 至 50 行，滚动范围 0 至 1。工具继续使用扁平对象。服务端只接收分页、带首格精确文字的可见行选择、滚动三种独立参数组合，在转发前拒绝混用、未知参数、布尔值和缺项。原生窗口、表格、可见性和身份检查完整保留。
- [JSON Schema 数字规则](https://json-schema.org/understanding-json-schema/reference/numeric)允许整数形式的 `1.0`。解码后的数值必须精确表示整数。初次单测发现 Foundation 混合数字比较可能把高精度小数误判为整数。对保留的十进制数再精确核验，补测越界、负数、布尔值和非有限值。上游 JSON 解码器已丢失的原始字面量精度无法恢复。
- `verify_text` 给出完整小写代次引用格式，`observe` 声明令牌格式、PID 范围并拒绝未知字段。工具的 [maxLength](https://json-schema.org/understanding-json-schema/reference/string) 只作字符数上界。实际表标识和首格分别限制为 256 和 1,024 个 UTF-8 字节，期望文字上限为 65,536 个 UTF-16 单元。引用存在、会话所有权、行是否可见、参数联动等仍由运行时检查。

本机 Debug 共 672 项 Swift 测试通过。SDK v1.32.3 和 v2.6.0 分别通过默认和命名会话的 41 个输入样例，合计 164 次判断。原生表格 16 项通过，包含首行分页、首行实选、AppKit 回调及拒绝前后选中状态不变。第一次观察回归在等待参数的原声明精确相等断言失败，已去除重复的字段说明，保留原声明及原断言。独立新窗口复测观察 45、SDK 9、表格 16 项均通过，10 个独立连接共 168 个协议应答通过。未连接实际业务表格。

```sh
swift test --jobs 2 --filter MCPInputContractTests
python3 -B scripts/mcp_read_contract_test.py .build/debug/xyzlcu-core
python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --table-rows
python3 -B scripts/identity_integration_test.py .build/debug/xyzlcu-core --observation
```

两代客户端使用第 11 项的独立 SDK 测试目录和 `--mcp-sdk`。

<a id="peers"></a>
## 16. 一个客户端只发了半条请求，其他客户端还能继续

参考 [Cua 12 月 28 日 19:05 UTC 的连接上限](https://github.com/trycua/cua/commit/8a07e2e7562321a3ba7147321db23ee3397acf89)和 [19:10 UTC 的慢连接隔离](https://github.com/trycua/cua/commit/fd85bfe376ab9f6e66393785df569aa9f8f254dc)。这里只调整已有的本地 Unix 套接字。未添加联网监听、转发或代理。

旧版在接收线程顺次读取、执行和写回。私有环境中，先让一个连接只发送 5 字节，80 毫秒后另发完整的 `sleep 0`，其执行截止时间为 1,800 毫秒。相同探针下，改动前的 Release 在 4,927 毫秒收到过期拒绝，当前 Release 在 2 毫秒成功。下面的完整传输测试又在 Release 上测得 6 毫秒。以上均为这台机器的单次样本。

- 服务最多接纳 4 个连接，计入正在读取、等待命令、执行和写回的连接。每个连接先检查本机用户，最多读 16 MiB，读时限 5 秒。探活、超限和未收齐请求不进入命令队列。完整请求按入队次序串行处理，连接先后不能保证执行顺序。依赖上一条结果时须等待并核对回执。
- 主线程命令执行保持串行，读取和写回在其他队列。命令开始前先取得两个回复名额中的一个，再检查请求截止时间。每份待写回复最多 128 MiB，写时限 10 秒。通过校验的显式 `__stop` 在返回前等待先前已产生的回复完成写入或结束写入尝试。信号退出及崩溃不提供此保证。
- 当 4 个连接或 2 个写入名额占满，后续工作仍会等待。以上限额不涵盖整个进程内存、内核监听积压或系统同步调用。慢速 AX 命令本身仍可能阻塞其他命令。发送成功不代表客户端已收到。连接丢失或超时后保留结果不确定性，禁止自动重放。调度服务、授权范围、应用及会话事务锁均未改动。

调试和 Release 各 672 项 Swift 测试通过。私有套接字脚本覆盖 4 个接收名额、2 个回复名额、断开释放、慢接收端、未结束和超限请求、64 个来自 8 个客户端的正常或过期请求、停止前逐字节收齐 64 份帮助文本。Release 两条 300 毫秒命令共耗时 624 毫秒。首次大回复测试误以为未知命令只返回标准错误，实际还有结构化标准输出。改用无副作用的内置帮助，核对整帧，通过 Debug 和 Release 复测。Release 原生窗口观察 45、隔离读取 15、命令时限 6、专注读取 11 项全过。没有对安装中的服务做压力测试。

```sh
swift test -c release --jobs 2
python3 -B scripts/transport_deadline_test.py .build/release/xyzlcu-core .build/release/xyzlcu
python3 -B scripts/identity_integration_test.py .build/release/xyzlcu-core --isolated-wait-text
```
