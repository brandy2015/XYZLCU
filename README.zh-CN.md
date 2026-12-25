<div align="center">

# XYZLCU

**高速、后台优先的 macOS 本地计算机操控引擎（CLI + MCP + 菜单栏 Agent）**

[![Release](https://img.shields.io/badge/release-v1.1.7-2563eb?style=flat-square)](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.7)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal%20(arm64%20%7C%20x86__64)-111827?style=flat-square&logo=apple)](https://github.com/brandy2015/XYZLCU/releases/latest)
[![Swift & C](https://img.shields.io/badge/Swift%20%26%20C-native-F05138?style=flat-square&logo=swift&logoColor=white)](Sources/)
[![MCP](https://img.shields.io/badge/MCP-stdio%20tools-10b981?style=flat-square)](docs/validation/MCP_DOCTOR.md)
[![i18n](https://img.shields.io/badge/i18n-12%20Languages%20%2B%20RTL-6366f1?style=flat-square)](Integrations/AgentControlCenter/Resources/)
[![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)](LICENSE)

<p>
<a href="README.md">English</a> · <strong>简体中文</strong> · <a href="docs/i18n/README.zh-Hant.md">繁體中文</a> · <a href="docs/i18n/README.ja.md">日本語</a> · <a href="docs/i18n/README.ko.md">한국어</a> · <a href="docs/i18n/README.de.md">Deutsch</a> · <a href="docs/i18n/README.fr.md">Français</a> · <a href="docs/i18n/README.es.md">Español</a> · <a href="docs/i18n/README.pt-BR.md">Português (Brasil)</a> · <a href="docs/i18n/README.it.md">Italiano</a> · <a href="docs/i18n/README.ru.md">Русский</a> · <a href="docs/i18n/README.ar.md">العربية</a>
</p>

</div>

---

**XYZLCU** 让终端或支持 Model Context Protocol（MCP）的客户端（如 **Codex**、**Claude**、**Cursor**）在后台读取并操作指定的 macOS 窗口，同时你可以在其他应用里继续自由使用鼠标和键盘。支持 **macOS 13+**（Universal 通用架构 `arm64` + `x86_64`）。

## 界面预览 — `XYZLCU.app` (v1.1.7)

全新设计的 **XYZLCU** 菜单栏控制中心提供原生卡片式**就绪检查**窗口、只读权限与 MCP 诊断、一键注册 Codex MCP、实时延迟监控，以及 **12 国原生语言**（含完整阿拉伯语 RTL 从右到左镜像排版）与菜单栏即时切换。

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/assets/agent-readiness-en.png" alt="XYZLCU 就绪检查（英文）" width="100%" /><br />
      <sub><b>English</b> — Readiness Check (All Ready)</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/agent-readiness-zh-hans.png" alt="XYZLCU 就绪检查（简体中文）" width="100%" /><br />
      <sub><b>简体中文</b> — 就绪检查与一键配置</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/assets/agent-readiness-ar-rtl.png" alt="XYZLCU 就绪检查（阿拉伯语 RTL）" width="100%" /><br />
      <sub><b>العربية (RTL)</b> — 完整从右到左镜像排版</sub>
    </td>
  </tr>
</table>

## 核心能力

| 模块 | 特性亮点 |
| --- | --- |
| **常驻守护与批处理** | 常驻守护进程（`xyzlcu serve`）、`batch` 与本机 `plan`（MCP `run_plan`，含等待与断言），以及五档速度预设（`normal` / `fast` / `turbo` / `instant` / `hyper`）。 |
| **真正后台操控** | 基于辅助功能 API 的无前景 `type` / `key` / 选择器或坐标 `click` / `scroll` / `drag` / `stroke --background`，可选 `--unminimize-restore` 自动恢复最小化窗口并还原。 |
| **本机 Vision OCR** | 内置 Apple Vision 本机 OCR（`ocr`、`ocr --private`、`find --ocr`、`click --ocr`、`locate`），无需联网或云端依赖。定位时先查 AX，再回退 OCR。 |
| **浏览器 DOM 桥** | 可选 `dom` 桥接，支持 Chrome/Electron（本机 CDP）与显式开启的 Safari JavaScript。 |
| **安全护栏与视觉反馈** | 截屏不可见悬浮层（`sharingType = .none`）、物理鼠标接管自动中止、双击 Esc 紧急停止、循环熔断、`guide` 只读模式、`session-scope` 白名单与剪贴板保护、`screenshot --private` 隐私截屏，以及六阶段延迟统计。 |
| **统一移动端控制** | `xyzlcu mobile` 统一封装 iOS Simulator（`simctl`）与 Android（`adb`），可与 `batch` 组合调用。 |
| **XYZLCU.app** | 菜单栏控制中心与全新就绪检查窗口：一键辅助功能/屏幕录制引导、访达定位、1.5 秒自动权限轮询、屏幕录制后一键重启、紧急停止行内恢复，以及一键注册 Codex MCP（自动备份配置并支持复制 JSON）。 |
| **12 国语言本地化** | 完整原生支持 `en`、`zh-Hans`、`zh-Hant`、`ja`、`ko`、`de`、`fr`、`es`、`pt-BR`、`it`、`ru`、`ar`（完整 RTL），菜单栏随时即时切换，无需重启。 |
| **实时流与校验点击** | 常驻内存帧流（`xyzlcu stream`、MCP `live_latest_frame`）、AX 校验点击（`checked-click` / `checked_click`），以及对接 OpenAI Realtime 与 Gemini Live 的 `xyzlcu live`。见 [Live Mode](docs/LIVE_MODE.md)。 |
| **MCP 深度集成** | `xyzlcu-core mcp` 通过 stdio 暴露含 `run_plan`、`locate`、`locate_click`、`drag`、`stroke`、实时流与 `checked_click` 的工具，兼容 3 个协议版本；可选 `lane` 隔离并发代理。`xyzlcu doctor --mcp` 四层检测核心程序、握手、`focus_status` 与客户端注册状态。 |
| **版本监控与一键升级** | `XYZLCU.app` 后台自动监控 GitHub Releases（启动后 15 秒与每 6 小时检查，可关闭），支持在菜单栏、就绪检查窗口及 CLI（`xyzlcu update` / `xyzlcu upgrade`）一键升级，安装前强制校验 SHA-256 与 Developer ID（`9GZYHL8TWB`）签名。 |

`v1.1.0` 已包含：`hyper` 速度档、常驻实时帧流、AX 校验点击、`xyzlcu live`，以及选择器后台点击、专注会话 + `--unminimize-restore`、`--assert-no-contention` 误报与 `ocr --private` 末行精度修复。详见[更新日志](CHANGELOG.md)与 [Live Mode](docs/LIVE_MODE.md)。

## 快速开始

### 1. 安装或升级（正式版 `v1.1.7`）

从 [GitHub Releases](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.7) 下载 `xyzlcu-v1.1.7-macos-universal.zip` 和 `SHA256SUMS`：

```sh
shasum -a 256 -c SHA256SUMS
unzip xyzlcu-v1.1.7-macos-universal.zip
cd xyzlcu-v1.1.7-macos-universal
./install.sh
xyzlcu --version && xyzlcu --client-version
```

发布 ZIP 是完整安装包：包含 `xyzlcu`、`xyzlcu-core` 和完整的通用版菜单栏应用 `XYZLCU.app`（Developer ID Application 正式签名，Team 9GZYHL8TWB），以及 `install.sh`。运行 `./install.sh` 会同时安装 `~/.local/bin/xyzlcu` + `xyzlcu-core` 与 `/Applications/XYZLCU.app`，移除旧的 `/Applications/XYZLCU Agent.app` 并启动菜单栏应用，目标 Mac 无需 Swift/Xcode 编译。

两条命令均应输出 `1.1.7`。如需随时回滚到上一个已安装版本，可执行 `./build.sh --rollback` 或 `python3 scripts/install_pair.py --rollback`。

### 2. 从源码编译安装

```sh
./build.sh --install
xyzlcu --version
```

### 3. 安装 `/Applications/XYZLCU.app`（稳定本地签名）

使用 `XYZLCU_AGENT_STABLE=1` 可让辅助功能与屏幕录制授权在重新编译后持续保留：

```sh
AGENT_STAGE="$(mktemp -d /tmp/xyzlcu-agent-XXXXXX)" && rm -rf "$AGENT_STAGE"
(cd Integrations/AgentControlCenter && XYZLCU_AGENT_STABLE=1 ./build.sh "$AGENT_STAGE")
rm -rf "/Applications/XYZLCU.app"
ditto "$AGENT_STAGE/XYZLCU.app" "/Applications/XYZLCU.app"
rm -rf "/Applications/XYZLCU Agent.app"  # remove the legacy bundle name, if present
rm -rf "$AGENT_STAGE"
open "/Applications/XYZLCU.app"
```

### 4. 连接 MCP 并验证就绪状态

```sh
# 注册到 Codex CLI（或直接在 XYZLCU 就绪检查窗口点击「一键注册」）
codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp

# 或打印适用于 Claude Desktop / Cursor 等客户端的 JSON 配置
xyzlcu mcp-config

# 运行完整四层 MCP 健康诊断
xyzlcu doctor --mcp
```

## 文档导航

| 文档 | 说明 |
| --- | --- |
| [智能体入门指南](docs/AGENT_QUICKSTART.zh-CN.md) ([English](docs/AGENT_QUICKSTART.md)) | 连接 Codex、Claude 或 Cursor 并完成第一次后台文档编辑。 |
| [用户手册](docs/USER_GUIDE.zh-CN.md) ([English](docs/USER_GUIDE.md)) | 专注模式、窗口锁、权限配置与常见问题排查。 |
| [XYZLCU 控制中心](Integrations/AgentControlCenter/README.md) | 菜单栏功能、就绪检查界面、稳定本地签名与 12 国语言说明。 |
| [MCP Doctor 诊断说明](docs/validation/MCP_DOCTOR.md) | `xyzlcu doctor --mcp` 四层检测项与客户端注册判定规则。 |
| [Live Mode](docs/LIVE_MODE.md) | `hyper` 速度档、常驻帧流、AX 校验点击与 `xyzlcu live`。 |
| [更新日志](CHANGELOG.md) | 包含 `v1.1.7`、`v1.1.6`、`v1.1.5`、`v1.1.4`、`v1.1.3`、`v1.1.1`、`v1.1.0`、`v1.0.1` 与 `v1.0.0` 的完整版本记录。 |
| [安全说明](SECURITY.md) · [参与贡献](CONTRIBUTING.md) | 安全模型、权限边界与贡献指南。 |

## `v1.1.7` 更新亮点

- **旧版本与残留清理**：`xyzlcu cache status` 与 `xyzlcu cache clean [--dry-run]` 现在也会处理旧的 XYZLCU 残留：`~/.local/bin` 里的 `macctl` 别名和带版本号的 `xyzlcu-<版本>` / `xyzlcu-core-<版本>`，`~/.local/lib/xyzlcu` 下的旧版本（清空后删除空目录），`~/.local/bin/.xyzlcu-install` 里的 `saved-*` 备份及其他过期条目，旧的 `/Applications/XYZLCU Agent.app`，`/tmp` 下非套接字的 `xyzlcu-*` 临时文件，以及 `~/.xyzlcu` 里遗留的旧截图、HTML/文本导出和 QA 二进制。加 `--no-legacy` 可只清理缓存。输出新增 `legacyFiles`、`legacyBytes`、`legacyPaths`、`removedLegacy` 和 `legacyFreedBytes`。
- **始终保留**：`~/.local/bin/xyzlcu`、`~/.local/bin/xyzlcu-core`、`.xyzlcu-install/active`、回滚槽 `previous`（以及它们引用的内容）、安装过程中的 `.stage-*` 目录、`/Applications/XYZLCU.app`、套接字与锁文件，以及 `agent-control.json`、sessions、transactions 等运行状态。
- **菜单与升级**：菜单栏「清理缓存」会显示并清理缓存和旧残留；`install.sh`（`xyzlcu upgrade` 也会调用）在安装后执行同样的清理，让之后的升级保持干净。安装时设置 `XYZLCU_SKIP_LEGACY_CLEANUP=1` 可跳过。

## `v1.1.7` 更新亮点

- **缓存清理**：新增 `xyzlcu cache`（或 `xyzlcu cache status`）查看 `~/.xyzlcu` 下可清理的缓存：旧截图目录 `store_shots`、`shots`、`captures`，临时目录 `tmp`/`cache`，轮转的 `latency.jsonl.*` 备份，以及过大的 `latency.jsonl` 多余部分。`xyzlcu cache clean [--dry-run]` 会清理这些缓存，并把 `latency.jsonl` 裁剪为最新 1,000 条。`agent-control.json`、套接字、锁文件和更新状态等运行状态与配置不会被删除。
- **延迟日志自动轮转**：`latency.jsonl` 超过 512 KB 时会原子地只保留最新 1,000 条，不再无限增长。
- **降低菜单栏空闲 CPU**：延迟摘要按日志的修改时间和大小缓存，变化时只读取最后 64 KB；空闲时守护进程探测由每 5 秒一次改为每 10 秒一次，打开菜单时仍会立即探测。
- **菜单中的清理缓存**：「守护进程与更新」二级菜单新增「清理缓存」，显示可清理大小，清理后显示释放的空间，12 种语言均已本地化。
- README 中把发布包内 `XYZLCU.app` 描述为 ad-hoc 签名的旧说明，已更正为使用官方 Developer ID 签名。

## `v1.1.5` 更新亮点

- **更紧凑的菜单栏下拉菜单**：`XYZLCU.app` 菜单改为更短、更原生的 macOS 布局（整体缩短约 40%），功能一个不少。
- **顶部状态栏**：32×32 pt 应用图标，粗体 `XYZLCU` 标题旁显示 `v1.1.5` 版本胶囊，副标题对比度更高；原来上下叠放的两个徽标合并为一个统一状态胶囊（如 `● 运行中 · 开放`）。
- **指标卡片**：「安全与范围」下的 4 行状态文字合并为一张圆角半透明卡片：第一行显示模式、应用范围与剪贴板状态，第二行显示派发状态和等宽数字的 p50/p95 延迟。
- **速度档位**：分区标题与当前档位说明放在分段控件上方的同一行。
- **快捷控制**：「人工接管」（暂停、停止或接管时变为「恢复派发」）与「紧急停止」（已停止或循环熔断时变为「重置接管 / 循环熔断」）并排组成双按钮栏。
- **二级菜单**：「Guide 只读模式」和「允许剪贴板读写」保留在一级菜单，其余控制项收进「控制与策略」「守护进程与更新」「语言」二级菜单，12 种语言（含阿拉伯语 RTL）均已本地化。
- **菜单栏 Logo 渲染**：矢量状态栏 Logo 改为栅格化为 1x 与 2x 位图，确保在菜单栏中稳定显示。

## `v1.1.4` 更新亮点

- **菜单栏 Logo**：原纯文字 `XYZLCU` 状态栏标题改为清晰的矢量模板 Logo（带指针箭头的 macOS 窗口），自动适配浅色与深色菜单栏；紧急停止时显示小方块角标，有可用更新时显示圆点角标。
- **菜单内显示 Logo 与版本号**：下拉菜单顶部在标题旁显示 `XYZLCU` 应用图标和 `v1.1.4` 版本胶囊，12 种语言（含阿拉伯语 RTL）均保持整齐。

## `v1.1.3` 更新亮点

- **原生 macOS 应用图标**：`XYZLCU.app` 现在内置银白金属风格应用图标 `AppIcon.icns`（`CFBundleIconFile`），在访达、程序坞和系统设置中显示。
- **Developer ID 正式签名**：发布包中的 `xyzlcu`、`xyzlcu-core` 与 `XYZLCU.app` 均使用 `Developer ID Application: Dalian Xinyuzhi Software Development Co., Ltd. (9GZYHL8TWB)` 正式签名并启用加固运行时（附安全时间戳），在任何一台 Mac 上升级后，辅助功能与屏幕录制授权都能保持有效。`build.sh`、`Integrations/AgentControlCenter/build.sh` 与 `scripts/package_release.sh` 会自动选用有效的 Developer ID Application 证书（可用 `XYZLCU_SIGN_IDENTITY` / `XYZLCU_AGENT_SIGN_IDENTITY` 指定），没有该证书的贡献者会回退到本地/ad-hoc 签名；`XYZLCU_AGENT_ADHOC=1` 仍可强制 ad-hoc。
- 就绪检查界面的「签名身份」一行与 `xyzlcu doctor --mcp` 会把 Developer ID 签名识别为稳定签名。
- `scripts/verify_release_archive.py` 同时支持并记录 Developer ID 签名（`signature: "developer-id"`、签发机构、Team ID）与贡献者的 ad-hoc 包，并校验 `XYZLCU.app/Contents/Resources/AppIcon.icns`。

## `v1.1.1` 更新亮点

- **完整发布包**：每个 GitHub Release ZIP（`xyzlcu-vX.Y.Z-macos-universal.zip`）现在都同时包含完整的通用版菜单栏应用 `XYZLCU.app`（12 国语言，使用官方 Developer ID 签名）、`xyzlcu`、`xyzlcu-core`，以及新增的 `install.sh`，一条命令即可安装命令行与 `/Applications/XYZLCU.app`，目标 Mac 无需编译。
- 菜单栏应用包名为 `XYZLCU.app`（原 `XYZLCU Agent.app`），Bundle ID `com.xyztech.xyzlcu.agent.control` 保持不变。
- `scripts/package_release.sh` 负责构建完整发布包，`scripts/verify_release_archive.py` 现在会强制校验包内的 `XYZLCU.app` 与 `install.sh`。

## `v1.1.0` 更新亮点

- **第 5 档速度 `hyper`（超瞬）**：位于 `instant` 之上，默认等待归零、输入合并、跳过叠加动画阻塞，菜单栏 12 国语言同步支持；Guide 模式、`focus` 锁、`--lane` 与后台零抢焦点隔离全部保留。
- **常驻实时帧流**：`xyzlcu stream start|stop|status|frame` 与 MCP `live_stream_*` / `live_latest_frame`，基于 ScreenCaptureKit 持续采集到内存环形缓冲。
- **AX 校验点击**：`checked-click`、`click --verify-target` 与 MCP `checked_click`，自动校验并吸附漂移坐标，超出 `--max-drift-pt` 则拒绝。
- **实时桥接**：`xyzlcu live` 对接 OpenAI Realtime 与 Gemini Live，密钥仅从环境变量读取。见 [Live Mode](docs/LIVE_MODE.md)。
- **对标 Skydive 的操控能力（PR #6）**：本地 `plan` / MCP `run_plan`、多 Agent `--lane` 隔离、`locate` / `locate-click`、后台 `drag` / `stroke --points`；并修复后台选择器点击、最小化 `focus` + `--unminimize-restore`、`--assert-no-contention` 误报与 `ocr --private` 精度。
- **MCP 工具增至 44 个**，并修复全部 12 份 README 的 HTML 语言切换栏。
