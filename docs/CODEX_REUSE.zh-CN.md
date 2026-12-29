# 快捷操作如何复用 Codex

开发版的 Codex 模式复用本机已登录的 Codex CLI。Codex 负责拟定按钮操作或起草文档，XYZLCU 负责核对目标、显示待确认的操作和执行。选择此模式时，任务文字和规划所需的按钮标题会交给 Codex 处理，可能经网络发送。只想在本机处理时，请选择本地模式。

## 从请求到确认

1. [QuickActionCodexHost](../Integrations/AgentControlCenter/QuickActionCodexHost.swift) 核对 ChatGPT 应用内 CLI 的路径和签名。[QuickActionCodexRunner](../Integrations/AgentControlCenter/QuickActionCodexRunner.swift) 在临时目录调用 `codex exec --json --output-schema <文件> -`。提示词通过标准输入传入，由 CLI 处理登录。面板不读取登录令牌，也不直接调用模型 API。两个参数分别控制[事件流和最终答复格式](https://github.com/openai/codex/blob/main/codex-rs/exec/src/cli.rs)，[exec 实现](https://github.com/openai/codex/blob/main/codex-rs/exec/src/lib.rs)负责加载输出约束。
2. [QuickCodexEvents](../Sources/IdentityProof/QuickCodexEvents.swift) 只接受[官方事件](https://github.com/openai/codex/blob/main/codex-rs/exec/src/exec_events.rs)中的一条路径，依次为 `thread.started`、`turn.started`、一次带 `agent_message` 的 `item.completed`、`turn.completed`。还须读到流结束、进程正常退出且返回码为零。工具事件、额外输出或缺失事件都会使本次结果失效。事件检查只能决定是否采纳结果，不能证明外部工具从未运行。
3. [按钮计划](../Sources/IdentityProof/QuickCodexPlan.swift)只能引用本次列出的按钮编号。用户确认后，[原有客户端](../Integrations/AgentControlCenter/QuickActionClient.swift)沿用指定窗口的辅助功能（AX）校验和按下流程。请另行核对目标应用的实际结果。[文档草稿](../Sources/IdentityProof/QuickCodexDraft.swift)分两次请求，先校验提纲，再按提纲核对正文。修改文稿时，只提交当前选中的版本和本次修改要求，用一次独立的请求获取新的完整纯文本。用户可以回到旧版本重新修改。未保存版本只留在内存中。

[AppKit 的延迟退出](https://developer.apple.com/documentation/appkit/nsapplication/terminatereply/terminatelater)会在模态循环中等待应用答复。预览版先核对未保存的文稿，再拒绝新规划请求。只对本次启动的临时规划器尝试中断，并在模态循环中检查其退出与清理。等待达到 2.5 秒上限后仍会退出，记录清理未确认。这个限制不保证远端停止，详见[退出样本](validation/CODEX_REVISIONS_20261227.md)。

[OpenAI 的 Skydive 帮助](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows)区分了 Mac 上的 X 和 Stop。在 XYZLCU 的 [Codex 面板](../Integrations/AgentControlCenter/QuickActionController.swift)中，**X 只收起面板**，任务和确认倒计时继续。**停止**会拦截后续步骤并丢弃迟到结果。已经发出的点击无法撤回，结果不明时不要自动重试。本地模式关闭面板、切换界面语言或退出时会清除待处理任务。

本地开发版新增顶部三处停靠位。拖动横条、应用图标或进度图标，接近目标后松手，按住 ⌥ 可保留自由位置。也可以右键选择。参考同一份官方说明，双 Esc 的时间窗调整为 1 秒。XYZLCU 的双 Esc 属于紧急停止，作用范围比面板中的单任务停止更广。已有辅助功能授权时菜单栏可监听全局按键。输入框内建议直接点击停止。恢复前先核对目标，避免重复操作。参见[停靠与接管验证](validation/SKYDIVE_TAKEOVER_20261229.md)。

## Safari · 2.0.0-rc.5

本地 RC5（49，未发布）支持在已绑定窗口按网页正文等待，核对按钮标题后只点击一次。截图预检和实际窗口验证分开报告。 [使用与边界](validation/SAFARI_WEB_RC5_20261229.md)。遇到 WEB_RESULT_UNCERTAIN 先只读核对，不重放。

## 本地 RC4 的窗口与输入保护

屏幕布局在拖动中变化时，主面板和进度条各自等待松手，再用最新的可见区域调整位置。有关联的附表时，等附表关闭。移动窗口不会重新提交任务，也不会延长确认期限。

CLI 或 MCP 批次已移动共享指针时，显式等待期间观察到新的按下或滚动计数，会中止本次队列。这里不采集字符，计数也不能判断发送者。位移越过阈值及双 Esc 仍按紧急停止处理。检查目标后再决定下一步。详见[本地验证与边界](validation/SKYDIVE_HANDOFF_RC4_20261229.md)。

## GitHub 参考与取舍

[OpenAI Codex](https://github.com/openai/codex/blob/main/LICENSE) 采用 Apache-2.0 许可。按 2026-12-26 查阅的 `main` 分支，[TypeScript SDK](https://github.com/openai/codex/blob/main/sdk/typescript/README.md) 每轮启动 `codex app-server`，通过 JSON-RPC 通信。[App Server](https://github.com/openai/codex/blob/main/codex-rs/app-server/README.md) 支持会话恢复和审批交互。快捷操作只需独立请求的进度与最终结果，直接使用 CLI 即可，无需另加 Node.js 运行时或维护会话协议。

以下三个项目均由第三方维护，非 OpenAI 官方产品。本次只参考设计，未复制其代码、安装这些项目或新增依赖。

| 参考实现与许可 | 借鉴之处 |
| --- | --- |
| [Open Skydive 的 ChatGPT 适配器](https://github.com/Anil-matcha/open-skydive/blob/main/src/openskydive/providers/chatgpt.py) · [MIT](https://github.com/Anil-matcha/open-skydive/blob/main/LICENSE) | 让现有 CLI 管理登录，限制传给子进程的环境变量。其 App Server 另有运行时 MCP 检查，不能据此推断 XYZLCU 具备同等检查。 |
| [CodexBar 的菜单控制器](https://github.com/steipete/CodexBar/blob/main/Sources/CodexBar/StatusItemController.swift) · [MIT](https://github.com/steipete/CodexBar/blob/main/LICENSE) | 菜单读取已有状态。XYZLCU 的面板通过 `onTaskChanged` 提供当前进度，重新打开已收起的面板无需重复请求。 |
| [CodexMonitor 的中断处理](https://github.com/Dimillian/CodexMonitor/blob/main/src/features/threads/hooks/useThreadMessaging.ts) · [MIT](https://github.com/Dimillian/CodexMonitor/blob/main/LICENSE) | 将停止请求关联到具体任务。XYZLCU 在本地按任务实例区分新旧请求，即使输入相同，也不沿用上一次的结果。 |

## 从本机文本开始

采用系统 [NSOpenPanel](https://developer.apple.com/documentation/appkit/nsopenpanel) 选择单个文件，关闭[自动解析别名](https://developer.apple.com/documentation/appkit/nsopenpanel/resolvesaliases)和[面板自动下载 iCloud 内容](https://developer.apple.com/documentation/appkit/nsopenpanel/candownloadubiquitouscontents)。读取时也核对本机卷、常规文件、别名、文件状态及 [FileManager.isUbiquitousItem](https://developer.apple.com/documentation/foundation/filemanager/isubiquitousitem%28at%3A%29)。这些是应用在当前时点能做的检查，不能据此推断第三方文件提供方完全离线。

参考 Apple [Swift System 的文件操作](https://github.com/apple/swift-system/blob/main/Sources/System/FileOperations.swift)并沿用本仓库 [ProtectedPolicy](../Sources/IdentityProof/ProtectedPolicy.swift) 中通过描述符检查身份、限制读取量的做法。实现位于 [QuickTextSource.swift](../Sources/IdentityProof/QuickTextSource.swift)，使用 Foundation 与 Darwin，未引入依赖。预览和提交分开，沿用现有 Codex 版本历史、单次请求与停止逻辑。

## 问过位置后说“点它”

[Skydive 官方说明](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows)展示了先定位再继续操作的方式。第三方项目 [Open Dev Society 的 OpenSkydive](https://github.com/Open-Dev-Society/OpenSkydive#how-it-works) 在[项目说明](https://raw.githubusercontent.com/Open-Dev-Society/OpenSkydive/main/README.md)中把直接命令与开放式规划分开，标明采用 AGPLv3。这里只借鉴交互流程，没有复制代码、加载其模型或安装其软件。对实现的判断限于可核对的说明，未能直接读取该项目的 Intent.swift。

XYZLCU 已有按钮解析、查找和确认流程。[短语识别](../Sources/IdentityProof/QuickCodexPlan.swift)只接受完整的短命令。[控制器](../Integrations/AgentControlCenter/QuickActionController.swift)沿用现有检查，单个刚标出的按钮只能跟进一次，保留 20 秒。外部窗口须重新读取并确认。两次对话不需要共享模型会话，也没有启用持续桌面采集。

面板用 AppKit 的 [performKeyEquivalent](https://developer.apple.com/documentation/appkit/nsresponder/performkeyequivalent%28with%3A%29) 处理 ⌘D，复用一次性的收尾口令。它不接管全局快捷键，也不控制麦克风。与 Skydive 的语音快捷键有差异，用户需要自行启动 [Mac 听写](https://support.apple.com/zh-cn/guide/mac-help/mh40584/27/mac/27)。[真实与模拟验证分别记录](validation/CODEX_FOLLOW_UP_20261227.md)。

## 直接输入和拖入原文

从 [CotEditor](https://github.com/coteditor/CotEditor/) 和 Apple 的 [NSTextView](https://developer.apple.com/documentation/appkit/nstextview) 文档核对原生纯文本编辑的方向。这里沿用 AppKit 的[工作表](https://developer.apple.com/documentation/appkit/nswindow/beginsheet%28_%3Acompletionhandler%3A%29)和[纯文本粘贴](https://developer.apple.com/documentation/appkit/nstextview/pasteasplaintext%28_%3A%29)，没有引入另一套编辑器。用户按键时由文本系统处理粘贴，预览不需要主动获取系统剪贴板。测试使用独立的测试粘贴板和 [readSelection](https://developer.apple.com/documentation/appkit/nstextview/readselection%28from%3A%29)。

[QuickActionTextEntry](../Integrations/AgentControlCenter/QuickActionTextEntry.swift) 采用 AppKit 的[拖放目标协议](https://developer.apple.com/documentation/appkit/nsdraggingdestination)。只接受这次 [draggingPasteboard](https://developer.apple.com/documentation/appkit/nsdragginginfo/draggingpasteboard) 中一项可复制文字。排除文件、网址和[延迟交付的文件类型](https://developer.apple.com/documentation/appkit/nsfilepromisereceiver/readabledraggedtypes)。多种格式共存时只取原始纯文本表示。不扫描其他窗口或下载文件。

接收后沿用 [QuickTextSource](../Sources/IdentityProof/QuickTextSource.swift) 的 UTF-8 检查、[文稿历史](../Sources/IdentityProof/QuickCodexDraft.swift)和原有单轮处理。手工输入的原文默认未保存。系统拖放提供方返回数据的耗时和分配量不受面板的 24 KiB 准入限制保证。见[验证与范围](validation/CODEX_TEXT_ENTRY_20261227.md)。

## 一次规划，逐项产出正文

[OpenAI Agents 的顺序编排示例](https://github.com/openai/openai-agents-python/blob/main/examples/agent_patterns/deterministic.py)演示了应用如何把多次生成串起来。对照 [Codex 的计划处理](https://github.com/openai/codex/blob/main/codex-rs/core/src/tools/handlers/plan.rs)和 [exec 事件结构](https://github.com/openai/codex/blob/main/codex-rs/exec/src/exec_events.rs)，模型报告进度和程序拿到完整结果需要分别判断。

本工程沿用 [Codex CLI 的启动和取消逻辑](../Integrations/AgentControlCenter/QuickActionCodexRunner.swift)与既有提纲、正文格式检查和版本选择。[WritingRun](../Sources/IdentityProof/QuickCodexDraft.swift) 只让整项已校验的文字进入下一次请求。任务卡在本地收妥这一项后打勾。原始事件和模型报告的待办状态不能直接解锁后续操作。没有引入 Python 或 Node 运行时，也没有复制第三方实现。[验证记录](validation/CODEX_WRITING_STEPS_20261227.md)。


## 运行中补充要求

[Skydive 帮助](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows)展示了在任务执行中补充要求的交互。[Codex App Server](https://developers.openai.com/codex/app-server/) 的 `turn/steer` 要求核对当前轮次。它使用的长连接会话和这个工程的独立 `codex exec` 进程有不同的生存期。[OpenAI Agents 的人工介入示例](https://github.com/openai/openai-agents-python/blob/main/examples/agent_patterns/human_in_the_loop.py)提供了保存当前运行状态、等待决定再继续的参考。

本次保留单次 CLI 进程和已有的任务对象。菜单的暂停请求需匹配当前步骤标识，决不能把过期的选择转给下一步。到达暂停点后保存通过检查的进度，释放当前执行循环。只有明确继续才从剩余项开始。补充文字随下一项及后续请求发送。应用不修改发出的请求、不新增常驻服务、不保存可重放的任务，也没有复制示例代码。[实现和验证](validation/CODEX_WRITING_PAUSE_20261227.md)。


## 面板输入和复制

开发预览以菜单栏应用运行。隔离样本在没有主菜单时复现了输入框和正文未响应 ⌘A。沿用原文编辑窗口的做法，使用 AppKit 的 [performKeyEquivalent](https://developer.apple.com/documentation/appkit/nsresponder/performkeyequivalent%28with%3A%29) 和 [currentEditor](https://developer.apple.com/documentation/appkit/nscontrol/currenteditor%28%29) 识别本窗口的当前编辑器。只读文字仅能选择、复制。没有引入全局键盘监听器或剪贴板管理依赖。

选区交给系统编辑器处理。私有板样本中，[writeSelection](https://developer.apple.com/documentation/appkit/nstextview/writeselection%28to%3Atypes%3A%29) 按编辑器提供的类型列表成功写入了三种文字。单传字符串类型在这台机器上失败。复制整版按钮采用 [prepareForNewContents](https://developer.apple.com/documentation/appkit/nspasteboard/preparefornewcontents%28with%3A%29) 和 [currentHostOnly](https://developer.apple.com/documentation/appkit/nspasteboard/contentsoptions/currenthostonly)。用户明确触发后才取通用剪贴板，内容替换后仍需另存。[实现和验证](validation/CODEX_TASK_EDITING_20261227.md)。

## 唤起后直接输入一句话

[Skydive 的 Mac 入口](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows)用快捷键打开顶部面板。[HotKey](https://github.com/soffes/HotKey) 包装了 Carbon 的快捷键注册和按键回调。[KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) 提供可自定义的全局快捷键。工程已有 [QuickActionShortcut](../Integrations/AgentControlCenter/QuickActionShortcut.swift) 管理两个可选组合键，按每次注册的标识过滤过期事件。本次沿用已有注册和取消逻辑，不增加全局监听、依赖、系统设置或语音识别服务。

[菜单控制器](../Integrations/AgentControlCenter/ControlCenter.swift)区分主动唤起、[重新打开应用](https://developer.apple.com/documentation/appkit/nsapplicationdelegate/applicationshouldhandlereopen%28_%3Ahasvisiblewindows%3A%29)和查看回执。独立预览只在当前进程中保存选项。打开前后均核对空白任务，再检查 [isKeyWindow](https://developer.apple.com/documentation/appkit/nswindow/iskeywindow) 和当前输入控件。输入仍来自 [Mac 听写](https://support.apple.com/zh-cn/guide/mac-help/mh40584/27/mac/27)或键盘。程序收到文字，无法判定由谁口述。等待期间以固定口令结尾的输入会发给 Codex，请勿输入敏感信息。[实现和验证](validation/CODEX_TASK_SUMMON_20261227.md)。

## 悬浮进度和停止

[Skydive 的桌面操作说明](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows)将收起和停止分开。[CodexBar](https://github.com/steipete/CodexBar) 展示了把紧凑状态放进 Mac 菜单栏的方式。这里继续复用菜单栏与进度回调，只从现有任务读取阶段、步数、秒数和派发次数。没有导入其他项目的额度、登录或进程管理逻辑。

[QuickProgressPanel](../Integrations/AgentControlCenter/QuickActionCompact.swift) 用 AppKit 的 [nonactivatingPanel](https://developer.apple.com/documentation/appkit/nswindow/stylemask-swift.struct/nonactivatingpanel)、[canBecomeKey](https://developer.apple.com/documentation/appkit/nswindow/canbecomekey) 与 [orderFront](https://developer.apple.com/documentation/appkit/nswindow/orderfront%28_%3A%29) 显示。按钮单独支持 [acceptsFirstMouse](https://developer.apple.com/documentation/appkit/nsview/acceptsfirstmouse%28for%3A%29)。[occlusionState](https://developer.apple.com/documentation/appkit/nswindow/occlusionstate-swift.property) 只在明确启动的联网自检中核对自有小窗至少部分可见。没有截屏、读取其他应用正文、注册新快捷键或请求授权。兼容目标仍为 macOS 13。见[本机验证](validation/CODEX_TASK_COMPACT_20261227.md)。

## 新建与切换文稿

[CodexSessionBar](https://github.com/lkuczborski/CodexSessionBar) 将新建和最近会话放在迷你窗口中。[codex-threads](https://github.com/kcosr/codex-threads) 说明了共享 App Server 会话的适用范围。这里仅借鉴前者的切换入口。工程现有的独立请求足以完成续改，无需启动共享服务器、读取其他会话或复制外部实现。

[文稿集合](../Sources/IdentityProof/QuickCodexDraft.swift) 复用现有版本记录，按编号交换当前稿和未显示的稿件。活动版本的原文仍由面板控制器按需提交。AppKit [弹出菜单](https://developer.apple.com/documentation/appkit/nsmenu/popup%28positioning%3Aat%3Ain%3A%29)只包含编号、版本数、保存状态与本机操作。切换前通过 [makeFirstResponder](https://developer.apple.com/documentation/appkit/nswindow/makefirstresponder%28_%3A%29) 结束本窗口当前编辑并再次核对输入。未改动系统输入源或全局剪贴板。详见[验证](validation/CODEX_DRAFT_SWITCHING_20261227.md)。

## 按应用、文稿或编号选择窗口

[Window Switcher](https://github.com/sean01zhang/window-switcher) 提供键盘找窗口的交互参考。[FFWF](https://github.com/intelligrit/ffwf) 支持用多个词缩小结果范围。XYZLCU 借鉴搜索入口和多词筛选，保留项目的窗口读取、手动选择、执行前核对与单独批准。没有引入这两个项目的代码、安装脚本、常驻服务或全局热键。

[本机筛选](../Sources/IdentityProof/QuickActionPolicy.swift)处理 [Core Graphics 已有的窗口列表](https://developer.apple.com/documentation/coregraphics/cgwindowlistcopywindowinfo%28_%3A_%3A%29)，标题不可用时仍可按应用名和完整数字编号选择。用 AppKit 的 [NSSearchField](https://developer.apple.com/documentation/appkit/nssearchfield) 和 [NSTableView](https://developer.apple.com/documentation/appkit/nstableview) 展示候选。搜索框和主面板都使用[非激活面板](https://developer.apple.com/documentation/appkit/nswindow/stylemask-swift.struct/nonactivatingpanel)，在明确选用或取消且原任务仍在时才尝试[恢复键盘焦点](https://developer.apple.com/documentation/appkit/nswindow/makekey%28%29)。[双窗口验证](validation/CODEX_WINDOW_SEARCH_20261227.md)记录了系统回调顺序和目标移动测试。


## 一句话选择分步写作

[Macrowhisper 的触发条件](https://github.com/ognistik/macrowhisper/blob/main/docs/triggers-and-conditions.md)给出了区分语音触发和应用上下文的参考。[Skydive 的帮助文档](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows)展示了文字、语音和停止任务的交互。这里只借鉴可明确辨认的入口。没有安装外部听写工具、驻留监听器或新的命令执行器。

[StepPhrase](../Sources/IdentityProof/QuickCodexDraft.swift)只解析本次已开启等待的输入，复用原有的分步写作模式名和末尾口令。[控制器](../Integrations/AgentControlCenter/QuickActionController.swift)在现有 90 秒期限内保留两秒提示，检查文稿、焦点和逐字输入，再交给原有 WritingRun。已有文稿仍需勾选后才能分步写作。每项沿用既有规划、分项校验和部分保留规则。见[验证记录](validation/CODEX_SPOKEN_STEPS_20261227.md)。


## 口令提交后自动显示进度小窗

沿用[现有的非激活进度面板](../Integrations/AgentControlCenter/QuickActionCompact.swift)和[口令提交入口](../Integrations/AgentControlCenter/QuickActionController.swift)。之前研究的 [CodexBar](https://github.com/steipete/CodexBar) 等菜单栏项目供交互参考。任务状态和停止仍由本机当前任务提供，不需要再装菜单栏软件或新增调度服务。

预览菜单开关只影响后来从空白任务开始的一次口令，保留提交前的明确提示。自动转入小窗与手动点击使用同一个入口。手动提交、已有文稿、原有输入和外部操作都保留完整面板。见[检查记录](validation/CODEX_AUTO_COMPACT_20261227.md)。


## 在进度小窗暂停分步写作

[小窗](../Integrations/AgentControlCenter/QuickActionCompact.swift)与主面板和菜单共用[当前写作任务](../Integrations/AgentControlCenter/QuickActionController.swift)的暂停资格。每个步骤绑定独立按钮，只在可暂停的步骤出现。继续操作由完整面板明确发起。没有新建推理通道、队列或后台驻留服务。已在本机核验[一次口令、自动小窗、暂停、补充和继续](validation/CODEX_COMPACT_PAUSE_20261227.md)。


## 示例先在本机修改

[SpotAsk](https://github.com/shiquda/SpotAsk) 的快捷输入与常用提示模板提供了交互参考。XYZLCU 已有各语言的任务示例，直接复用这些示例和原生编辑器的选择、撤销与重做。没有加入新的 AI 后端、跨应用选区读取、模板服务或第三方代码。

沿用 [AppKit 的窗口事件](https://developer.apple.com/documentation/appkit/nswindow/sendevent%28_%3A%29)，在 [QuickPanel](../Integrations/AgentControlCenter/QuickActionView.swift) 只对相应的事件类型读取 [isARepeat](https://developer.apple.com/documentation/appkit/nsevent/isarepeat) 和 [clickCount](https://developer.apple.com/documentation/appkit/nsevent/clickcount)。[隔离样本](validation/CODEX_EXAMPLE_PREVIEW_20261227.md)用合成事件复现了多发一次的风险。没有新增后台键盘或鼠标监听器。


## 这次只说一句

沿用 [SpotAsk](https://github.com/shiquda/SpotAsk) 的单入口思路，复用项目已有的口令、后台规划、分步写作和进度小窗。单次菜单命令会核对同一任务和目标，用过即失效，无需新建快捷键服务或存储启动偏好。没有复制第三方代码。

[Apple 的 menuNeedsUpdate](https://developer.apple.com/documentation/appkit/nsmenudelegate/menuneedsupdate%28_%3A%29) 允许在这里更新菜单项。[menuWillOpen](https://developer.apple.com/documentation/appkit/nsmenudelegate/menuwillopen%28_%3A%29) 明确要求避免在该回调增删改菜单项。[控制中心](../Integrations/AgentControlCenter/ControlCenter.swift) 在更新阶段生成独立菜单项，执行时再检查目标、空白输入与接收焦点的编辑器。[单次口令验证](validation/CODEX_ONE_PHRASE_20261227.md)包含旧菜单项、切换目标、失焦和到期。

## 从本机 PNG 读取文字

参考 [macos-vision-ocr](https://github.com/eurobertlogan/macos-vision-ocr) 和 [mac-ocr](https://github.com/privatenumber/mac-ocr) 的本机图片输入方式。XYZLCU 已有 [Vision 运行时](../Sources/xyzlcu/VisionOCRRuntime.swift)、[识别时间与取消控制](../Sources/IdentityProof/OCRRecognitionBudget.swift)以及受限文件读取。复用这三部分和原文编辑器，没有安装命令行工具、引入其他模型或复制第三方代码。

- [图片入口](../Sources/IdentityProof/QuickImageSource.swift)按照 [PNG 规范](https://www.w3.org/TR/png-3/)检查块边界、结束块、连续图像数据与单帧，复用系统 [zlib 的 crc32](https://www.zlib.net/manual.html) 检查损坏。CRC 只能检查数据完整性，不能认证发布者。用 [ImageIO](https://developer.apple.com/documentation/imageio/cgimagesourcecreatethumbnailatindex%28_%3A_%3A_%3A%29) 解码，按方向处理像素并铺白色背景。
- [共享 Vision 调用](../Sources/IdentityProof/VisionTextRecognition.swift)仍用 [VNRecognizeTextRequest](https://developer.apple.com/documentation/vision/vnrecognizetextrequest)。窗口路径保持原来的坐标换算、置信度和窗口范围约束。文件只取文字。两条路径都由原有时限控制调用 [cancel()](https://developer.apple.com/documentation/vision/vnrequest/cancel%28%29)，迟到结果不能发布。选择图片不截屏。
- [本机校对](validation/CODEX_IMAGE_TEXT_20261227.md)把 Vision 输出交给原文编辑器，另行提交任务后才使用已校对的文字。拖动文字的规则不变，文件仍只能通过文件选择器选取。

## 用键盘整理文稿

[Apple 的 Mac 快捷键说明](https://support.apple.com/zh-cn/102650)列出常用的打开、保存与新建操作。[CotEditor 的快捷键讨论](https://github.com/coteditor/CotEditor/issues/839)也提到覆盖已有键位会造成意外编辑。XYZLCU 复用 [AppKit 的 performKeyEquivalent](https://developer.apple.com/documentation/appkit/nsresponder/performkeyequivalent%28with%3A%29) 和 [面板](../Integrations/AgentControlCenter/QuickActionView.swift)上可用的三个按钮。⌘O 选择一份本机资料，⌘N 在内存中保留当前文稿再打开空白任务。⌘S 打开另存框，始终另存到新文件。

[保存入口](../Integrations/AgentControlCenter/QuickActionController.swift)在选取文件前后都检查可见版本和 UTF-8 字节，写入沿用 Foundation [withoutOverwriting](https://developer.apple.com/documentation/foundation/nsdata/writingoptions/withoutoverwriting)。没有增加热键服务、第三方代码或依赖。[隔离验证](validation/CODEX_DRAFT_KEYS_20261227.md)将 AppKit 打开和取消、模拟选择后的临时文件写入、其他窗口的拒绝分别记录。

## 按钮步骤多留一秒

[Skydive 的使用说明](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows)将操作快慢和模型速度分开。[Microsoft Playwright 的调试指南](https://github.com/microsoft/playwright/blob/main/docs/src/debug.md)展示了用 `slowMo` 留出观察时间的方式。这里复用项目原有的异步等待和步骤回执，无需安装浏览器驱动或引入另一套操作引擎。

[预览选项](../Integrations/AgentControlCenter/ControlCenter.swift)只在独立预览的本次运行有效。[按钮等待时间](../Sources/IdentityProof/QuickActionPolicy.swift)保持练习区 650 毫秒和外部窗口 550 毫秒的默认值，显式启用时各加一秒。[执行前核对](../Integrations/AgentControlCenter/QuickActionController.swift)针对当前任务、显示计划和目标，在等待结束后继续执行原有的时效和身份检查。额外时间计入原有的确认期限，不用于重复请求、绕过操作限制或改变全局控制模式。见[本机实测](validation/CODEX_BUTTON_PREVIEW_20261227.md)。

## 暂停后补一句再继续

[Skydive 帮助](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows)允许在任务中追加说明。参考 [CodexMonitor 对当前任务标识的处理](https://github.com/Dimillian/CodexMonitor/blob/main/src/features/threads/hooks/useThreadMessaging.ts)，沿用本项目的暂停标识、原始目标核对和有序写作循环。一个待续任务只接受本次暂停的补充。没有给已发出的请求插入新提示，也没有接入常驻录音或新增依赖。

[面板](../Integrations/AgentControlCenter/QuickActionController.swift)复用 AppKit 文本框和原有计时器。键盘或[系统听写](https://support.apple.com/zh-cn/guide/mac-help/mh40584/27/mac/27)产生文本后，只有显示「已暂停」且主动开启等待，补充框才会识别单独的收尾口令。原始输入和模型输出不参与补充口令识别。[解析与分隔](../Sources/IdentityProof/QuickCodexDraft.swift)同时覆盖首次提交和暂停后继续。[对照与验证](validation/CODEX_SPOKEN_GUIDANCE_20261227.md)。

补充核查了上轮的系统保存面板。[Apple 对 NSSavePanel.ok(_:) 的说明](https://developer.apple.com/documentation/appkit/nssavepanel/ok%28_%3A%29?changes=__4_5)指出不能用程序触发保存按钮。正式路径保留人工确认。隔离测试分别核对系统面板打开、取消、模拟选择的回调和临时文件实际写入，未把它们合并计算为真实点击保存。

## 从暂停的小窗展开再回去

[agent-monitor](https://github.com/seschulz/agent-monitor)展示了可移动的任务进度窗，[CoderBar](https://github.com/helloyulife/CoderBar)提供了多显示器放置选择。这里继续使用现有 [QuickProgressPanel](../Integrations/AgentControlCenter/QuickActionCompact.swift) 和 [AppKit 非激活面板](https://developer.apple.com/documentation/appkit/nswindow/stylemask-swift.struct/nonactivatingpanel)，没有复制代码、注册会话钩子或新增依赖。

从真正暂停的小窗点进度展开时，[控制器](../Integrations/AgentControlCenter/QuickActionController.swift)短暂记录该次暂停、屏幕对象、可用范围和两扇自有窗口的位置。恢复前重新核对 [window.screen](https://developer.apple.com/documentation/appkit/nswindow/screen) 和 [visibleFrame](https://developer.apple.com/documentation/appkit/nsscreen/visibleframe)，计算可用区域内的位置。手动继续、取消口令、切换焦点或移动大面板都不触发自动返回。小窗使用新的控件和独立回调，只显示阶段与计数。没有跨任务的位置记忆。见[对照验证](validation/CODEX_GUIDANCE_RETURN_20261227.md)。

## 一份文稿保留一条写作要求

[Skydive 的自定义指令](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows)允许用户交代工作偏好。[SpotAsk 的预设](https://github.com/shiquda/SpotAsk)展示了在菜单栏助手里复用提示的做法。XYZLCU 把范围收窄到当前打开的一份文稿。点击图钉即可查看、修改或移除，默认没有要求。沿用 [History 和 WritingRun](../Sources/IdentityProof/QuickCodexDraft.swift) 携带这条可选要求。每次请求单独编码为 `writing_style`，本次任务和暂停时的补充优先。没有引入其他客户端、模型路由或持久化偏好库。

[编辑面板](../Integrations/AgentControlCenter/QuickActionWritingStyle.swift)复用已有的键盘处理。提交时沿用版本切换和另存前使用的正文核对逻辑，并再次检查实际显示的文稿、说明和本稿要求。规划结果被接受后文稿区会显示步骤，后续使用同一轮已经核对的材料。查看[版本、正文和迟到结果的测试](validation/CODEX_WRITING_STYLE_20261227.md)。

## 选一段开始新任务

[Reword](https://github.com/lucmir/reword)和[RayWrite](https://github.com/net-snix/RayWrite)展示了选中文字后用快捷键开始处理的交互。XYZLCU 用 [NSTextView 的选区](https://developer.apple.com/documentation/appkit/nstextview/selectedranges)和[选区变化通知](https://developer.apple.com/documentation/appkit/nstextview/didchangeselectionnotification)驱动本面板里的“选段新建”。仅读取当前正文视图的单一连续范围。没有读取外部窗口选择、模拟复制粘贴或新增依赖。

[文稿工作区](../Sources/IdentityProof/QuickCodexDraft.swift)先核对 UTF-16 长度、字符边界和本机原文大小，再创建独立的未保存原文。沿用已有切稿和本机预览逻辑，原稿的待发输入与写作要求留在原稿。仅划选时提交范围仍是全文。要限制范围，请确认已经切到独立新稿再提交。[选段测试](validation/CODEX_DRAFT_EXCERPT_20261227.md)。

## 菜单里的停止只用于当前任务

[CodexMonitor 的停止处理](https://github.com/Dimillian/CodexMonitor/blob/main/src/features/threads/hooks/useThreadMessaging.ts)把中断关联到任务。XYZLCU 的[菜单栏](../Integrations/AgentControlCenter/ControlCenter.swift)复用已有任务标识和 AppKit 的 [representedObject](https://developer.apple.com/documentation/appkit/nsmenuitem/representedobject)、[menu](https://developer.apple.com/documentation/appkit/nsmenuitem/menu) 及[动作派送](https://developer.apple.com/documentation/appkit/nsapplication/sendaction%28_%3Ato%3Afrom%3A%29)。菜单动作只对产生它的任务有效，换任务时换菜单项。暂停时间直接取自已有的任务生命周期，不读取 Codex 历史记录。[查看旧动作复现及计时验证](validation/CODEX_STOP_AND_TIME_20261227.md)。


## 待确认按钮和倒计时

大面板沿用[当前菜单项和任务身份的核对方式](validation/CODEX_STOP_AND_TIME_20261227.md)，结合 AppKit [局部更换子视图](https://developer.apple.com/documentation/appkit/nsview/replacesubview%28_%3Awith%3A%29) 和 [NSControl 动作派送](https://developer.apple.com/documentation/appkit/nscontrol/sendaction%28_%3Ato%3A%29)。确认和下一步按具体步骤划分，暂停和继续沿用写作的暂停标识。计时使用现有 [ContinuousClock](https://developer.apple.com/documentation/swift/continuousclock) 和 [Task.sleep](https://developer.apple.com/documentation/swift/task/sleep%28until%3Atolerance%3Aclock%3A%29) 等到下一次实际秒数变化。原来等待到期的检查继续独立执行。[核验方法和记录](validation/CODEX_PANEL_ACTIONS_20261227.md)。


## 选中后说一句

沿用 [Reword](https://github.com/lucmir/reword) 和 [RayWrite](https://github.com/net-snix/RayWrite) 的选区入口思路。Quick 在自己的正文里复用选段副本、[本机口令和进度小窗](validation/CODEX_ONE_PHRASE_20261227.md)。新建后单独检查文稿编号、版本、全文和发送范围提示。只在核对过的新副本里等一次口令，取词不用系统剪贴板，听写由系统负责。[步骤及实测](validation/CODEX_EXCERPT_VOICE_20261227.md)。

## 选段改写后回到原稿

[Draft](https://github.com/Zer0codestuff/Draft) 的交互先展示改动，再核对来源选区。Quick 已知本次选取的精确范围，沿用自己的文稿历史和 [AppKit 文稿弹窗](https://developer.apple.com/documentation/appkit/nswindow/beginsheet%28_%3Acompletionhandler%3A%29)，在两份全文中标出替换位置。确认后再次核对版本、UTF-8 字节与边界，追加本机新版本。没有引入通用差异算法或第三方库，不需要写入别的应用或剪贴板。[验证记录](validation/CODEX_EXCERPT_MERGE_20261227.md)。

## 重新显示隐藏任务的进度

[AgentMicro](https://github.com/fizzy718/AgentMicro) 的菜单栏入口能查看正在进行的 Codex 任务。Quick 沿用现有的单个任务、进度视图和停止入口，在菜单打开时按 [NSMenuDelegate](https://developer.apple.com/documentation/appkit/nsmenudelegate/menuneedsupdate%28_%3A%29) 重新判断是否能找回小窗。实际显示复用 [orderFront](https://developer.apple.com/documentation/appkit/nswindow/orderfront%28_%3A%29)。不读其他 Codex 会话，不加监控进程。

[菜单](../Integrations/AgentControlCenter/ControlCenter.swift)核对当前任务和控件本身。[面板控制器](../Integrations/AgentControlCenter/QuickActionController.swift)只保存本次隐藏时的位置、屏幕引用标识和可用范围。显示小窗不会再次调用模型、确认任何步骤或刷新期限。[隔离样本与实际验证](validation/CODEX_RESTORE_PROGRESS_20261227.md)。

## 空白面板里直接等一句话

[Kev Voice](https://github.com/martinbowling/kev-voice) 用浮动输入栏容纳打字和语音操作。[Skydive 的帮助](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows)说明了用户可以选择文字或说话，并在操作中停止。Quick 将原有一次口令放在空白文稿和练习区的输入提示旁。输入继续由 macOS 字段编辑器处理，使用 [makeFirstResponder](https://developer.apple.com/documentation/appkit/nswindow/makefirstresponder%28_%3A%29) 后再次核对当前面板与编辑器。没有引入新的录音、识别、键鼠监听或设备控制后端。

[面板控件](../Integrations/AgentControlCenter/QuickActionView.swift)在目标切换和取消后更新实体按钮，防止延迟动作重复开启口令。保留菜单入口和原有收尾口令、停止路径与超时。[操作步骤和样本](validation/CODEX_PANEL_PHRASE_20261227.md)。

## 一起处理几份材料

[File Bundler](https://github.com/dsfaccini/filebundler) 将选择文件、检查集合和导出分开。Quick 复用已有文稿与版本选择，只提供文稿编号和当前版本。用 [AppKit 工作表](https://developer.apple.com/documentation/appkit/nswindow/beginsheet%28_%3Acompletionhandler%3A%29) 勾选，在本机看合并后的完整文字，另外提交才交给 Codex。文稿中不加入路径、标题、原指令、其他版本或样式。没有新增目录扫描、剪贴板中转、服务器、第三方依赖或自动执行。[本机验证](validation/CODEX_DRAFT_COLLECTION_20261227.md)。


## 全文和选段的入口

复用现有的口令解析、文稿版本校验、Codex 规划、分项写作和进度小窗。根据 AppKit 的 [selectedRanges](https://developer.apple.com/documentation/appkit/nstextview/selectedranges) 单独验证只有一个有效的零长度光标范围，避免把不连续选区当作全文请求。点击「全文说一句」会先核对版本，再用 [makeFirstResponder](https://developer.apple.com/documentation/appkit/nswindow/makefirstresponder%28_%3A%29) 切入 Quick 自有要求框，切换后重新检查。复用 Mac 的普通文本输入能力，未增加收音组件或键盘监听。[本机验证](validation/CODEX_FULL_PHRASE_20261227.md)。


## 小窗里的每一步与补充要求

[StepperView](https://github.com/badrinathvm/StepperView) 用不同标记区分步骤。[VoiceInk 的菜单栏示例](https://github.com/aulakhs/VoiceInk) 在小浮窗中提示当前阶段。结合 Apple 的[进度指示器指南](https://developer.apple.com/design/human-interface-guidelines/progress-indicators)，Quick 直接使用已有计划的序号与已保留项数。实心段表示走过的步骤，空心框表示正在处理的步骤，细线标出后续步骤。保留原有文字，在[增强对比度](https://developer.apple.com/documentation/appkit/nsworkspace/accessibilitydisplayshouldincreasecontrast)开启时使用标签颜色。没有总数或点击结果未知时不画刻度。

这次只复用项目内的 [QuickProgressPanel](../Integrations/AgentControlCenter/QuickActionCompact.swift) 和 [QuickActionController](../Integrations/AgentControlCenter/QuickActionController.swift)。小窗仍不能取得键盘焦点。点击波形打开原面板，再用 [makeFirstResponder](https://developer.apple.com/documentation/appkit/nswindow/makefirstresponder%28_%3A%29) 和实际编辑器身份核对输入位置。[clickCount](https://developer.apple.com/documentation/appkit/nsevent/clickcount) 只在鼠标事件上查看，避免刚点暂停又连点新出现的按钮。普通展开不启用口令。没有引入 SwiftUI 组件、语音引擎、新依赖、剪贴板写入或额外权限。[检查记录](validation/CODEX_PROGRESS_STEPS_20261227.md)。

## 外部计划确认后查看进度

[CodexMonitor](https://github.com/Dimillian/CodexMonitor) 在桌面端提供执行过程和审批入口。参考 [Apple 的开关设计指南](https://developer.apple.com/design/human-interface-guidelines/toggles) 和 [AppKit 的原生复选框](https://developer.apple.com/documentation/appkit/nsbutton/init%28checkboxwithtitle%3Atarget%3Aaction%3A%29)，Quick 把“确认后进小窗”放到完整计划下方。勾选只决定查看进度的位置，点击“确认计划”才会进入已有的执行流程。每份新计划默认不勾选。

本机继续用 [QuickActionController](../Integrations/AgentControlCenter/QuickActionController.swift) 核对计划和目标，沿用 [QuickProgressPanel](../Integrations/AgentControlCenter/QuickActionCompact.swift) 的进度与停止控件。没有引入第二套客户端、依赖或后台服务。固定计划演练和已登录 Codex 分列在[验证记录](validation/CODEX_APPROVAL_PROGRESS_20261227.md)中。


## 长标题窗口的核对和常见否定口令

[AltTab 的应用名与标题讨论](https://github.com/lwouis/alt-tab-macos/issues/1568)涉及用两种信息区分窗口。Quick 继续用既有的窗口选择框，确认页复用 [QuickWindowCell](../Integrations/AgentControlCenter/QuickActionWindowSearch.swift) 显示应用名和标题，窗口编号用独立字段。编号来源是最初选定的窗口，标题、悬停提示和模型回复都不能用来推断编号。没有引入新的窗口管理依赖。

[Skydive 使用说明](https://help.openai.com/en/articles/20001745-using-skydive-on-mac-and-windows)介绍了如何停止任务。Quick 仍只接收输入到当前框内的文字。复用 [QuickCodexDraft](../Sources/IdentityProof/QuickCodexDraft.swift) 的一次性口令解析，在本机同时检查计时和回车两条路径。发现常见否定结尾时，原文字节保留在编辑器，不需要把内容发送给模型判断。可识别的表达有限，取消请用对应按键。[实际检查](validation/CODEX_REVIEW_AND_CUE_20261227.md)。


## 2.0 RC1 的小窗位置和版本标记

[Maccy 的焦点问题记录](https://github.com/p0deje/Maccy/issues/144)展示了弹窗夺走焦点后影响原应用输入的情况。这里继续使用项目的[非激活进度小窗](../Integrations/AgentControlCenter/QuickActionCompact.swift)，只在当前任务里记住小窗位置。展开计划时取一次屏幕和主面板的位置，返回时再查 [NSScreen.visibleFrame](https://developer.apple.com/documentation/appkit/nsscreen/visibleframe)。如果用户已移动完整面板或可用屏幕区域变化，就按现有规则重新定位。复用位置时重新创建操作按钮，旧的停止按钮无法操作新任务。

按照 [Apple 版本号格式](https://developer.apple.com/help/glossary/version-number/)，系统版本栏使用 `2.0.0`，项目现有的 `XYZLCUDevelopmentVersion` 保留完整的 `2.0.0-rc.1`。菜单、核心和命令行共用这个候选版本号。构建检查与[归档校验](../scripts/verify_release_archive.py)分别核对这两处信息。继续复用 [Codex CLI](https://github.com/openai/codex)，没有新增包依赖或常驻服务。[本机验证](validation/XYZLCU_2_0_0_RC1_20261227.md)。
