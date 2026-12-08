# 用 Codex、Claude 或 Cursor 操作一个窗口

[English](AGENT_QUICKSTART.md) · [安装 XYZLCU](../README.zh-CN.md#安装与升级) · [完整用户手册](USER_GUIDE.zh-CN.md)

## 先在聊天框里试一句

> 请实际调用 XYZLCU 的 `focus_status`，只告诉我当前有没有选中的窗口。

看到工具调用，并收到“当前没有选中窗口”或“已有专注窗口”，就已连通。直接做下面的空白文稿练习即可。若助手说找不到工具，先看[首次连接](#首次连接)。这一步只查状态，无需截图。

## 第一次让助手动手

在 Mac 上打开“文本编辑”，新建一份**空白文稿**。为便于识别，可以先把它存为 `XYZLCU-test`。把下面整段发给助手，之后你可以切回别的应用继续用鼠标。

> 请用 XYZLCU 只操作“文本编辑”里我新建的空白测试文稿。先检查有没有其他任务正在使用窗口，再从“文本编辑”的可见窗口中选目标。如果认不出是哪一份，先让我选。确认正文为空后，把它改成“周四 15:00 开会”，读回正文告诉我结果，然后结束本次专注。请保持我的鼠标原位。

**成功时**，测试文稿里会出现“周四 15:00 开会”，助手能读回同一句话，最后报告已结束专注。跑边可用时会标出所选窗口，结束后消失。如果你只想试读，可以把请求改成“告诉我这份测试文稿的正文是否为空，然后结束专注”。

平时也可以直接说“只读这个窗口里名为‘状态’的字段”“切换到第二份测试文稿，确认窗口后再继续”或“结束你刚才启动的专注”。如果助手报告窗口已关闭或控件不支持后台操作，重新选择目标或手动完成那一步即可。

## 首次连接

在**要操作的那台 Mac** 上安装 XYZLCU，打开本地运行的智能体客户端。用默认安装位置时，在终端复制这一行。它会打印配置，里面的 `command` 是你的 Mac 上可以直接使用的完整路径。

```sh
"$HOME/.local/bin/xyzlcu" mcp-config
```

如果提示找不到这个文件，先完成[安装与版本检查](../README.zh-CN.md#安装与升级)。自定义安装位置的用户可在能运行 XYZLCU 的终端执行 `xyzlcu mcp-config`。下面只选你正在使用的客户端。

| 你的客户端 | 一次性设置 |
| --- | --- |
| **Codex 桌面端** | 打开 **设置 → MCP servers → Add server**，名称填 `xyzlcu`，类型选 `STDIO`。命令栏粘贴上面输出的 `command` 路径，参数栏单独填 `mcp`。保存并按界面提示重启。 |
| **Codex 命令行** | 默认安装时，在终端运行 `codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp`。打开新的本地 Codex 会话。相同 Codex 主机上的桌面端和命令行共享配置，选一种方式添加即可。[Codex 设置说明](https://developers.openai.com/codex/mcp/) |
| **Claude Code 命令行** | 在要使用的项目目录运行 `claude mcp add --transport stdio xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp`。默认配置仅供你在该项目使用。启动本地 Claude Code，输入 `/mcp` 查看连接。[Claude Code MCP 设置](https://code.claude.com/docs/en/mcp) |
| **Claude Desktop** | 打开 **Settings → Developer → Edit Config**，或在访达按 **⌘⇧G** 打开 `~/Library/Application Support/Claude`，编辑或创建 `claude_desktop_config.json`。按下方说明加入配置，再用 **⌘Q** 完全退出并重开 Claude。[Claude Desktop 本地配置](https://modelcontextprotocol.io/docs/develop/connect-local-servers) |
| **Cursor** | 在本机编辑或创建个人配置 `~/.cursor/mcp.json`，按下方说明加入配置，在 Cursor 的 MCP 工具设置中启用 `xyzlcu`。打开本地项目的 Agent 聊天。[Cursor MCP 设置](https://cursor.com/docs/mcp) |

**Claude Desktop 和 Cursor 的 JSON 怎么填？** 新建的空文件可粘贴上面命令的完整输出。已有配置时，只把 `mcpServers` 里的 `xyzlcu` 条目合并进去，保留其他服务。路径用输出里的实际值。保存后，回到聊天框重试最上面的那句话。

## 卡在哪一步

| 看到的情况 | 直接这样做 |
| --- | --- |
| 助手只解释功能，没有工具调用 | 发“请现在实际调用 XYZLCU 的 `focus_status`，把调用结果告诉我”。如果工具列表里没有 `xyzlcu`，复查启动命令、单独的 `mcp` 参数，并重新连接本地会话。在 Mac 上运行 `xyzlcu doctor --mcp`。退出码 1 表示二进制或握手失败。退出码 0 且注册状态为警告，表示服务有响应，但客户端没有注册或已停用。 |
| 助手完全看不到 xyzlcu 工具 | 运行 `xyzlcu doctor --mcp`，查看 `registration`。ChatGPT 的 Instant 和 High 对话不会执行本地 MCP。请改用 Codex、本地 Work，或 Secure MCP Tunnel。 |
| 能连上，但读写提示需要权限 | 在**刚才报错的聊天**中发“用 XYZLCU 的 `check` 只检查 `accessibility`，告诉我应给哪个应用授权”。照返回的宿主名，在 **系统设置 → 隐私与安全性 → 辅助功能** 开启，再回同一聊天复查。这个文字练习只需要辅助功能。 |
| 助手每次调用工具前都弹确认框 | 查看弹窗来自哪个程序。智能体客户端控制单次工具批准；macOS 的权限状态可以用上一行单独核对。 |
| 发现已有窗口绑定，或列表里有多份相似文稿 | 让助手保留已有任务，或告诉它你要接着操作哪一份。窗口重开后应重新列出并选择。 |
| 跑边没出现 | 让助手读 `focus_status`。若 `available` 为 `true` 且窗口编号正确，仍可继续。若为 `false`，恢复或重新选择窗口。 |

需要把调用顺序交给另一个智能体时，可以让它阅读仓库里的[智能体操作说明](../AGENTS.md)。

多个智能体并行时使用不同的 XYZLCU_SESSION，并分别用 XYZLCU_SESSION=agent-name xyzlcu mcp-config 导出配置。各自绑定真实窗口编号，不要共用会话名。详见 [独立会话说明](validation/INDEPENDENT_AGENT_SESSIONS.md)。
