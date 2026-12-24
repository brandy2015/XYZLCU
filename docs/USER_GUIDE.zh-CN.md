# XYZLCU 用户手册

[English](USER_GUIDE.md) · [安装、校验和首次试用](../README.zh-CN.md) · [更新日志](../CHANGELOG.md) · [Agent 控制中心](../Integrations/AgentControlCenter/README.md)

如果你想让助手操作一份文稿，自己在另一款应用里继续用鼠标，请使用 **专注模式**。只需取一张窗口截图时，可以单独使用窗口锁。两种方式都应先选定窗口，并在任务结束时释放它。

## 在 Codex 或其他 MCP 客户端中使用

第一次使用 Codex、Claude 或 Cursor 时，可按客户端选择接入步骤，再复制聊天示例，在一份空白文稿里试用。[智能体入门指南](AGENT_QUICKSTART.zh-CN.md)

先按[首页快速开始](../README.zh-CN.md#快速开始)安装 `v1.0.1` 正式版。在终端执行 `xyzlcu --client-version`、`xyzlcu --version` 和 `xyzlcu doctor --mcp`，确认两端版本均为 `1.0.1`，且接入客户端后 `doctor --mcp` 返回 `registration.status: "pass"`。RC9 适用范围以实际验收为准，不能据此认定任意 Safari 文本编辑可用；独立 Lab 0.1.10 不在安装包中。

**已安装 Codex CLI** 的用户可以用下面两行注册并查看本地工具。这里使用安装器的默认路径。如果你选过其他安装目录，请换成那个目录中的 `xyzlcu-core` 绝对路径。

```sh
codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp
codex mcp get xyzlcu
```

**接受 JSON 配置的客户端**可以运行 `xyzlcu mcp-config`，把输出中 `mcpServers` 下面的 `xyzlcu` 条目合并到现有设置，保留其他工具。重新连接客户端或打开新会话，用 `focus_status` 查看状态。返回结果中的 `active` 表示是否已选定专注窗口。如果另一项任务正在使用它，等那项任务结束后再选新窗口。

若要区分安装损坏和客户端未注册，在 Mac 上运行 `xyzlcu doctor --mcp`。退出码 1 表示二进制或 MCP 握手失败。退出码 0 且注册状态为警告，表示服务本身有响应。ChatGPT 的 Instant 和 High 对话不会执行本地 MCP；请使用 Codex、本地 Work，或 Secure MCP Tunnel。见[检查 MCP 是否就绪](../README.zh-CN.md#检查-mcp-是否就绪)。

| 你想做什么 | MCP 工具 | 参数示例 |
| --- | --- | --- |
| 列出文本编辑的窗口 | `windows` | `{"app":"com.apple.TextEdit"}` |
| 选中其中一扇窗口 | `focus` | `{"action":"start","window_id":123}`，把 123 换成返回的 `id` |
| 只读查看控件 | `observe` | `{"snapshot":true}` |
| 预览编号控件 | `dry_run` | `{"ref":"#1","action":"press"}` |
| 只指向控件、不操作 | `guide` | `{"ref":"#1","label":"正文","circle":true}` |
| 按编号操作并读回 | `act` | `{"ref":"#1","action":"press"}` |
| 替换测试文稿的正文 | `set_text` | `{"role":"AXTextArea","text":"周四 15:00 开会"}` |
| 等待界面出现指定文字 | `wait_text` | `{"text":"周四 15:00 开会","timeout":5}` |
| 结束专注 | `focus` | `{"action":"stop"}` |

## 在终端选对窗口和控件

1. 在“文本编辑”打开空白测试文稿，运行 `xyzlcu windows --app com.apple.TextEdit`。输出里 `id` 是窗口编号，`pid` 是应用进程号。同一进程可有多扇窗口。标题为空或相似时，先收起无关窗口，再根据位置和大小确认目标。
2. 运行 `xyzlcu focus start --app com.apple.TextEdit --window-id 123`，把 123 换成已确认的 **窗口编号**。运行 `xyzlcu focus status`，核对 `app`、`windowId`，以及 `active` 和 `available` 均为 `true`。跑边只是视觉提示。启动时加 `--no-border` 可以关闭它。
3. 运行 `xyzlcu observe` 查看内容，再用 `xyzlcu ax --compact --text` 查看控件角色和名称。紧凑列表里显示的是简称。例如，列表中的 `TextArea` 在命令里写作 `AXTextArea`，`Button` 写作 `AXButton`。如果空白文稿只有一个 `TextArea`，可以运行下面两行。第一行会**替换整个文本框**，第二行读取 `value` 供核对。

```sh
xyzlcu set-text --role AXTextArea "周四 15:00 开会"
xyzlcu value --role AXTextArea
```

若有多个相同角色的控件，用实际出现的 `--title` 和 `--role` 一起定位。若要按编号选择，在终端先运行 `xyzlcu serve --background`，再运行 `xyzlcu ax --compact --text`。例如，可用 `xyzlcu value --ref 3` 核对刚列出的第 3 号控件。编号只在保存它们的同一进程中有效。切换窗口或界面变化后，重新列出控件。反复读取同一界面时，可用 `xyzlcu observe --snapshot` 取出 `snapshot` 字段，再把它传给 `xyzlcu observe --since TOKEN`。`unchanged: true` 表示这次读到的摘要相同。

要改另一份文稿，运行 `xyzlcu focus switch --window-id 456`，用新窗口的实际编号替换 456。切换失败会保留原选择，应先查 `focus status` 再继续写入。完成后运行 `xyzlcu focus stop`；再查状态应为 `active: false`。默认配置下，这个账户的终端和 MCP 会话共享窗口绑定。在一个会话里切换或停止专注，也会影响另一个会话。

### 查找按钮、滚动并展开内容

在已启动的专注会话中，以 `ax --compact --text` 返回的角色和名称为准。假设列表中有名为“展开详情”的按钮，先运行 `xyzlcu find --role AXButton --title "展开详情"` 查找它，再用 `xyzlcu scroll-to --role AXButton --title "展开详情"` 将它移入可见区域。确定要打开时，运行 `xyzlcu press --role AXButton --title "展开详情"`，再用 `observe` 确认详情是否出现。MCP 中对应的工具是 `find`、`scroll_to` 和 `press`，都可以传入 `{"role":"AXButton","title":"展开详情"}`。请将示例名称换成你在应用中看到的名称。

### 选择原生下拉菜单（0.12.3 开发候选）

在候选版中，先核对专注窗口，再按实际观察到的完整下拉框标题和菜单项名称选择：

```sh
xyzlcu select --popup "周期" --item "1 年" --timeout 8
```

仅当原生临时菜单能够证明属于选定窗口内的下拉框时才执行。结果须为 `verified: true`，并用 `observe` 再次核对当前值。归属不明的已打开菜单、重名项、禁用项、其他窗口及输入竞争仍会拒绝；先关闭无关菜单，再重新观察。若 AXPress 已发出但读回失败，不代表没有发生操作，不应盲目重试。此次不覆盖非原生 AX 菜单的自定义网页弹层。0.13.0 已包含本修复。

## 只截取指定窗口

若只想为某扇窗口保存图片，可让实际执行截图的宿主获得屏幕录制权限，再用普通窗口锁。先用 `xyzlcu focus status` 和 `xyzlcu lock --status` 确认当前会话状态。若仍在执行别的任务，先完成那个任务，再开始截图。

从 `xyzlcu windows --app com.apple.TextEdit` 的**同一行**取 `pid` 和 `id`，将下面两个示例数字分别替换。两行之间的 `&&` 确保只有成功锁定目标才会截图。在可写目录执行，选择一个新文件名。

```sh
xyzlcu lock --pid 1234 --window-id 123 && \
  xyzlcu screenshot --out test-window.png
```

打开生成的 PNG 核对内容。看到 `axWindow: false` 仍可以尝试截图，这条路径使用屏幕录制权限。完成或遇到错误后，运行 `xyzlcu unlock` 释放普通锁。专注会话对应的结束命令是 `xyzlcu focus stop`。开发者如需核对截取前后的窗口绑定，可查阅 [practical 截图接口](IDENTITY_PROOF_PRACTICAL.md)。

## 权限反复提示或操作失败

从**实际失败的那个客户端**检查。终端和桌面客户端可能对应不同的 macOS 授权宿主；使用后台服务时，启动服务的应用也可能是宿主。

| 现象 | 怎么处理 | 如何确认 |
| --- | --- | --- |
| 终端提示 `command not found: xyzlcu` | 默认安装后，可先运行 `"$HOME/.local/bin/xyzlcu" --version`。若成功，把 `export PATH="$HOME/.local/bin:$PATH"` 加入当前 shell 的启动文件，zsh 用户可用 `~/.zshrc`。 | 新开终端，运行 `xyzlcu --version`。 |
| 读取或编辑控件失败 | 终端运行 `xyzlcu check --permission accessibility`，MCP 调用 `check` 并传入 `{"permission":"accessibility"}`。按 `responsibleProcessInfo` 在“系统设置 → 隐私与安全性 → 辅助功能”中找到宿主。 | 在原客户端复查，`accessibility` 应为 `true`。 |
| 能读取控件，截图却失败 | 用同样方法检查 `screen-recording`，在屏幕录制设置中为返回的宿主开启。录制操作时如提示监听输入，再检查 `input-monitoring`。 | 原客户端的 `screenRecording` 或 `inputMonitoring` 显示对应状态。 |
| 已经授权，仍反复询问 | 比较两次检查返回的宿主。已有焦点绑定时按 `settingsGuidance` 手动开启。工具每次运行前由客户端弹出的批准框由客户端管理。 | 回到同一客户端执行只读 `observe`。若系统明确要求退出并重新打开宿主，在重新连接后再查。 |
| 找不到窗口或收到 `FOCUS_TARGET_UNAVAILABLE` | 恢复已最小化的窗口，用 `windows --app` 重新列出。窗口重新打开后编号可能改变。 | 切换到新编号，再核对 `focus status` 的 `windowId` 和 `available`。 |
| 收到 `FOCUS_SCOPE_REFUSED`，或某个按钮操作失败 | 用 `observe` 查窗口内是否有可操作的控件。专注模式支持目标应用提供的辅助功能动作；自绘按钮、拖动和应用级菜单可能需要手动操作。 | 查看控件值或可见状态；有些应用响应动作时可能自行来到前台。 |
| 选窗后收到 `LOCK_FAILED` | 用 `focus status` 和 `lock --status` 查看状态。若启动专注失败，用正确的窗口编号重新启动或运行 `focus stop`。若普通锁失败，重新锁定目标或运行 `unlock`。 | 执行下一条操作前，先确认状态符合预期。 |
| `--ref` 失效，或第二次调用找不到编号 | 在同一终端后台服务或同一 MCP 连接重新运行 `ax --compact`，然后用新编号，或改用角色和标题。 | 先读回控件或核对名称，再执行写入。 |
| 升级后仍显示旧版本 | 运行 `command -v xyzlcu` 和 `xyzlcu --client-version` 核对安装位置与客户端版本，重新连接 MCP。使用终端服务时，在空闲时执行 `xyzlcu serve --stop`，再执行 `xyzlcu serve --background`。 | 核对客户端和核心均为所选发行版本。回滚需完整旧版和兼容的调度元数据，详见首页；不要删除检查点强行降级。 |

## 停用或卸载

1. 完成手头任务，执行 `xyzlcu focus stop` 结束专注。如果用的是普通窗口锁，执行 `xyzlcu unlock`。运行 `xyzlcu serve --status`，如果显示服务正在运行，用 `xyzlcu serve --stop` 停止它。
2. 如果按上面的 Codex 步骤注册过服务，运行 `codex mcp remove xyzlcu`。对于使用 JSON 的客户端，移除 `mcpServers` 中的 `xyzlcu` 条目，然后断开或重启该连接。只想暂停使用的话，到这里即可。
3. 如需卸载默认安装的程序，在访达按 **⌘⇧G** 打开 `~/.local/bin`，按 **⌘⇧.** 显示隐藏项目。将 `xyzlcu`、`xyzlcu-core` 和 `.xyzlcu-install` 这三项移到废纸篓。最后一项含供回退的上一套程序。若使用自定义安装目录，请在那个目录处理这三项。macOS 权限属于运行它的宿主，在系统设置中撤销终端或 MCP 客户端的权限会影响同一宿主中的其他工具。

## 反馈问题

向项目反馈时，提供版本、失败的命令或工具名、权限布尔值、错误代码和最小复现步骤即可。窗口标题、文稿、截图、诊断输出里的账户路径都可能含隐私，请先检查再分享。[问题反馈与贡献](../CONTRIBUTING.md) · [私密安全报告](../SECURITY.md)

### 系统文件选择器（开发候选 0.12.3-dev.2）

先绑定原始文档窗口，再通过正确的上传控件打开文件选择器。使用 file-panel 检查、按绝对路径选中文件、展开目录以及单独确认。只有已读回且明确匹配的绝对文件路径才能确认；系统面板关闭不等于网站已保存。具体命令、安全边界和实测范围见 [文件选择器验收记录](validation/SCOPED_FILE_PANEL.md)。默认只容许能保守判定为目标范围外的被动活动，离散键鼠事件或目标状态不明确仍会拒绝；显式严格模式不变。

文件面板新增 --row-select-path PATH：通过文件行公开的可写 AXSelected 属性选中明确路径，不会替换已选中的其他文件。--cancel 安全取消已绑定面板。selectionState 为 singlePathButConfirmationDisabled 时只代表已验证选中路径，不能确认上传，更不代表上传成功。

M62 本地修复版支持可证明祖先目录链的多列分栏视图，以及显式 --open-path PATH（MCP open_path）原生文件项动作。拒绝歧义和强制点击禁用确认按钮；面板关闭仍需独立核验接收方结果。详见 [M62 实测记录](validation/M62_FILE_PANEL_FOLLOWUP_20261207.md)。

### 多智能体独立会话（0.13.0-dev.1）

为每个智能体设置不同的 XYZLCU_SESSION，例如 asc-agent、xcode-agent。通过 windows 查询实际窗口编号，再运行 focus start --window-id 实际编号 --no-border。使用相同环境变量运行 observe、set-text、click-el、file-panel 等，或通过 mcp-config 导出独立 MCP。不同应用进程可并行，同一应用写入保守互斥；前台目标、未知归属和不支持 AX 的控件拒绝，不回退到全局键鼠。详见 [实现与验收边界](validation/INDEPENDENT_AGENT_SESSIONS.md)。

0.13.0-dev.2 新增窗口独占认领。WINDOW_ALREADY_RESERVED 表示当前窗口由其他会话持有，不能抢占、修改归属文件或停止他人的会话；应选择另一个窗口或由原所有者主动释放。WINDOW_RESERVATION_UNAVAILABLE 表示归属记录无法验证，应停止操作并报告。详见 [窗口归属验收](validation/EXCLUSIVE_WINDOW_OWNERSHIP.md)。

SESSION_TRANSACTION_BUSY 与 APP_TRANSACTION_BUSY 表示此次请求未取得事务锁、未发送修改。重新确认目标后才可以有限重试。超时、操作结果不明或窗口归属冲突不得盲目重试。详见 [并发压力验收](validation/AGENT_TRANSACTION_STRESS.md)。

使用 worker-status TASK_UUID 或 MCP worker_status 查询同会话最新异步记录。对不确定结果，独立观察目标后才可使用 worker-ack TASK_UUID --accept-uncertainty；不取消任务、不强制释放锁、不自动重试。详见 [任务状态与限制](validation/AX_WORKER_RECEIPTS.md)。

worker-status 新增工作进程身份、记录年龄及两个事务锁的独立瞬时观察。它们仅用于诊断，不证明目标已停止、不授权重试或强制解锁。详见 [异常退出验收](validation/AX_WORKER_EXIT_DIAGNOSTICS.md)。

使用 table-rows 或 MCP table_rows 操作已绑定窗口中具有准确 AXIdentifier 的原生表格。分页、滚动、选择为互斥操作；选择必须提供可见行的零基索引和准确首单元格文本。详见 [原生表格验收与限制](validation/SCOPED_TABLE_ROWS.md)。

web-choice / MCP web_choice 仅支持已打开且有明确 AX 名称的组、唯一启用按钮和独立状态按钮的新旧标题回读。详见 [专项验收与限制](validation/SCOPED_WEB_CHOICE.md)。

range-control / MCP range_control 支持原生滑块准确标识、旧值及范围校验和新值回读，不支持任意拖放。详见 [专项验收](validation/SCOPED_RANGE_CONTROLS.md)。
