# XYZLCU 0.13.0

[English](README.md) · [使用手册](docs/USER_GUIDE.zh-CN.md) · [本版说明](docs/RELEASE_NOTES_0.13.0.md) · [安全说明](SECURITY.md)

XYZLCU 让终端或支持 MCP 的客户端操作一个 macOS 窗口，同时你可以在别的应用里继续用鼠标。专注模式通过所选窗口的辅助功能控件读取文字、编辑、点击和滚动。可选的紫青色跑边标出当前目标。需要 macOS 13 或更高版本。

## 在智能体的聊天框里试用

第一次连接时，按你使用的客户端选择接入步骤。[Codex、Claude 和 Cursor 入门指南](docs/AGENT_QUICKSTART.zh-CN.md)

如果已经连好，把下面这句话发给助手。它只查询状态。

> 请调用 XYZLCU 的 `focus_status` 工具，告诉我现在是否已经选中了一个窗口。

## 安装与升级

在仓库首页打开 **Releases → v0.13.0 → Assets**，将 `xyzlcu-v0.13.0-macos-universal.zip` 和 `SHA256SUMS` 下载到同一文件夹。安装包同时支持 Apple 芯片和 Intel 芯片，安装时需要 Python 3。

在存放这两个文件的文件夹打开终端，先校验安装包。

```sh
shasum -a 256 -c SHA256SUMS
```

看到 `xyzlcu-v0.13.0-macos-universal.zip: OK` 后，再解压并安装。如果校验失败，从同一个版本页重新下载这两个文件。

```sh
unzip xyzlcu-v0.13.0-macos-universal.zip
cd xyzlcu-v0.13.0-macos-universal
python3 install_pair.py --from-build .
export PATH="$HOME/.local/bin:$PATH"
xyzlcu --version
```

看到 `xyzlcu 0.13.0` 即可开始使用。安装器会校验客户端和核心程序，并一起安装。`export` 在当前终端生效。若希望以后在 zsh 中也能直接输入 `xyzlcu`，把这行加入 `~/.zshrc` 一次即可，也可以用 `"$HOME/.local/bin/xyzlcu"` 运行。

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

运行 `./scripts/unit_test.sh` 可执行不操作桌面的单元测试。构建后运行 `./scripts/selftest.sh` 可检查命令行和 MCP。以下两组实测会创建临时测试窗口，建议从需要验证授权的宿主中执行。

```sh
python3 -B scripts/identity_integration_test.py build/xyzlcu-core --focus
python3 -B scripts/identity_integration_test.py build/xyzlcu-core --lock-capture
```

历史配对测试使用含 144 个按钮的窗口，每个版本、每种场景计时 16 次 MCP 调用。从 0.12.0 到 0.12.1，`wait_text` 查找靠前标签的中位耗时从 5.54 降至 1.54 毫秒，查找靠后标签从 16.64 降至 7.53 毫秒。可用 `python3 -B scripts/identity_integration_test.py /path/to/older/xyzlcu-core --text-wait-perf build/xyzlcu-core build/text-wait-results.json` 在自己的机器上比较。参见[更新记录](CHANGELOG.md)和[贡献指南](CONTRIBUTING.md)。

选择窗口、常用操作和错误处理请见[中文使用手册](docs/USER_GUIDE.zh-CN.md)。

XYZLCU 受 [LCU](https://github.com/amontlabs/lcu) 启发并独立实现。参见[许可证](LICENSE)。

### 多智能体独立控制与窗口独占（开发候选 0.13.0-dev.2）

每个智能体使用独立的 XYZLCU_SESSION，绑定真实窗口编号，不同应用可并行进行 AX 操作；同一应用写操作保守串行。窗口由一个会话独占认领，其他会话无法抢占。遇到 WINDOW_ALREADY_RESERVED 应由原会话主动释放或选择其他窗口，不能修改锁文件绕过限制。详细说明见 [窗口独占认领与验收](docs/validation/EXCLUSIVE_WINDOW_OWNERSHIP.md)。

0.13.0-dev.3 增加私有锁记录原子发布及 [20 客户端并发压力验收](docs/validation/AGENT_TRANSACTION_STRESS.md)。仅明确未发送操作的 SESSION_TRANSACTION_BUSY / APP_TRANSACTION_BUSY 可在重新确认目标后有限重试；不得自动重试超时或结果不明确的动作。

0.13.0-dev.4 新增 [异步 AX 任务状态查询](docs/validation/AX_WORKER_RECEIPTS.md)。API 错误不等于操作未发生；显式确认不确定记录不是取消、成功或重试授权。

0.13.0-dev.5 增加 [工作进程异常退出与锁诊断](docs/validation/AX_WORKER_EXIT_DIAGNOSTICS.md)，真实测试表明工作进程退出后目标仍可能完成原操作，不能自动重试。

0.13.0-dev.6 新增 [原生表格定向控制](docs/validation/SCOPED_TABLE_ROWS.md)，支持分页、独立滚动和可见行精确选择。相同文本的重复业务记录不能仅靠行索引确定身份。

0.13.0-dev.7 新增 [自定义网页菜单定向选择](docs/validation/SCOPED_WEB_CHOICE.md)，限定已打开的有名组、准确按钮及独立状态回读，不注入网页脚本。

0.13.0-dev.8 新增 [原生滑块语义控制](docs/validation/SCOPED_RANGE_CONTROLS.md)，以准确标识、旧值及范围校验执行 AXValue 修改，不模拟拖拽。
