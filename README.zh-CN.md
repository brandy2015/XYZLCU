# XYZLCU 0.12.2

[English](README.md) · [更新记录](CHANGELOG.md) · [安全说明](SECURITY.md)

XYZLCU 让终端或支持 MCP 的客户端操作一个 macOS 窗口，同时你可以在别的应用里继续用鼠标。专注模式通过所选窗口的辅助功能控件读取文字、编辑、点击和滚动。可选的紫青色跑边标出当前目标。需要 macOS 13 或更高版本。

## 安装与升级

在本仓库的 **Releases** 页面下载 macOS 通用 ZIP 包并解压。从包含 `xyzlcu`、`xyzlcu-core` 和 `install_pair.py` 的解压目录打开终端，使用 Python 3 执行以下命令。

```sh
python3 install_pair.py --from-build .
export PATH="$HOME/.local/bin:$PATH"
xyzlcu --version
```

当前版本应显示 `xyzlcu 0.12.2`。安装器会校验两个可执行文件并一起切换。要恢复上一次完整安装，在解压目录运行 `python3 install_pair.py --rollback`。升级或回退后，重新连接已打开的 MCP 会话。正在运行的守护进程也可能需要重启。

如需从源码构建，准备好 macOS 编译工具，在对应版本的源码目录执行 `./build.sh --install`。想先在项目内试用，可运行 `./build.sh`，然后使用 `./build/xyzlcu`。在源码目录也可运行 `./build.sh --rollback` 回退。

## 用两份文稿试一遍

下面是两个测试窗口都就绪后连接 MCP 的实录。跑边先标出左侧文稿，写完会议时间后移到右侧。两次写入分别更新各自选中的字段。

![XYZLCU 在左窗写入会议时间，再把跑边切到右窗更新待办事项](docs/focus-demo.gif)

先在“文本编辑”中新建一份空白文稿。第一条命令会列出这个应用的可见窗口。启动专注前，把示例中的 `123` 换为空白文稿的窗口编号。写入命令会替换所选文本区域的内容。

```sh
xyzlcu windows --app com.apple.TextEdit
xyzlcu focus start --window-id 123
xyzlcu observe
xyzlcu set-text --role AXTextArea "周四 15:00 开会"
xyzlcu focus status
xyzlcu focus stop
```

专注期间，你可以切到别的应用继续用鼠标。要让 XYZLCU 改另一份文稿，在结束专注前运行 `xyzlcu focus switch --window-id N`，其中 `N` 是第二份文稿的实际窗口编号。切换失败会保留原选择。如果使用编号定位控件，切换后重新运行 `xyzlcu ax --compact` 获取新编号。

**0.12.2 的变化。** 终端和 MCP 的 `windows` 都支持按进程号、完整应用名或应用标识筛选。省略筛选条件时会列出不同应用的窗口。跑边跟随窗口移动和缩放，被遮挡的部分会隐藏，系统开启“减少动态效果”时使用静态边框。跑边启动失败时仍可操作已选窗口，`focus status` 会显示 `borderStatus` 为 `unavailable`。如需关闭跑边，启动专注时加上 `--no-border`。

## 连接 MCP 客户端

运行 `xyzlcu mcp-config`，将生成的 `mcpServers` 条目合并到客户端的 MCP 设置，再重新连接。生成的配置使用本机可执行文件的绝对路径。下面的工具可以依次试用，示例窗口编号须换成 `windows` 返回的真实编号。

| 工具 | 参数 | 效果 |
| --- | --- | --- |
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

XYZLCU 受 [LCU](https://github.com/amontlabs/lcu) 启发并独立实现。参见[许可证](LICENSE)。
