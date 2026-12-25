<div align="center">

# XYZLCU

**高速、背景優先的 macOS 本機電腦操控引擎（CLI + MCP + 選單列 Agent）**

[![Release](https://img.shields.io/badge/release-v1.1.4-2563eb?style=flat-square)](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.4)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal%20(arm64%20%7C%20x86__64)-111827?style=flat-square&logo=apple)](https://github.com/brandy2015/XYZLCU/releases/latest)
[![Swift & C](https://img.shields.io/badge/Swift%20%26%20C-native-F05138?style=flat-square&logo=swift&logoColor=white)](../../Sources/)
[![MCP](https://img.shields.io/badge/MCP-44%20Tools%20%C2%B7%20stdio-10b981?style=flat-square)](../validation/MCP_DOCTOR.md)
[![i18n](https://img.shields.io/badge/i18n-12%20Languages%20%2B%20RTL-6366f1?style=flat-square)](../../Integrations/AgentControlCenter/Resources/)
[![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)](../../LICENSE)

<p>
<a href="../../README.md">English</a> · <a href="../../README.zh-CN.md">简体中文</a> · <strong>繁體中文</strong> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <a href="README.es.md">Español</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.it.md">Italiano</a> · <a href="README.ru.md">Русский</a> · <a href="README.ar.md">العربية</a>
</p>

</div>

---

**XYZLCU** 讓終端機或支援 Model Context Protocol（MCP）的用戶端（如 **Codex**、**Claude**、**Cursor**）在背景讀取並操作指定的 macOS 視窗，同時你可以在其他應用程式中繼續自由使用滑鼠與鍵盤。支援 **macOS 13+**（Universal 通用架構 `arm64` + `x86_64`）。

## 介面預覽 — `XYZLCU.app` (v1.1.4)

全新設計的 **XYZLCU** 選單列控制中心提供原生卡片式**就緒檢查**視窗、唯讀權限與 MCP 診斷、一鍵註冊 Codex MCP、即時延遲監控，以及 **12 國原生語言**（含完整阿拉伯語 RTL 由右至左鏡像排版）與選單列即時切換。

<table>
  <tr>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-en.png" alt="XYZLCU 就緒檢查（英文）" width="100%" /><br />
      <sub><b>English</b> — Readiness Check (All Ready)</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-zh-hans.png" alt="XYZLCU 就緒檢查（中文）" width="100%" /><br />
      <sub><b>中文</b> — 就緒檢查與一鍵設定</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-ar-rtl.png" alt="XYZLCU 就緒檢查（阿拉伯語 RTL）" width="100%" /><br />
      <sub><b>العربية (RTL)</b> — 完整由右至左鏡像排版</sub>
    </td>
  </tr>
</table>

## 核心能力

| 模組 | 特色亮點 |
| --- | --- |
| **常駐守護與批次處理** | 常駐守護行程（`xyzlcu serve`）、`batch` 批次指令打包，以及五段速度設定（`normal` / `fast` / `turbo` / `instant` / `hyper`）。 |
| **真正背景操控** | 透過輔助使用 API 執行無前景 `type` / `key` / `click` / `scroll --background`，可選 `--unminimize-restore` 自動還原並重新最小化。 |
| **本機 Vision OCR** | 內建 Apple Vision 本機 OCR（`ocr`、`find --ocr`、`click --ocr`），零雲端相依。 |
| **瀏覽器 DOM 橋接** | 可選 `dom` 橋接，支援 Chrome/Electron（本機 CDP）與顯式開啟的 Safari JavaScript。 |
| **安全護欄與視覺回饋** | 截圖不可見覆蓋層（`sharingType = .none`）、實體滑鼠接管自動中止、連按兩次 Esc 緊急停止、迴圈熔斷、`guide` 唯讀模式、`session-scope` 白名單與剪貼簿保護、`screenshot --private` 隱私截圖，以及六階段延遲遙測。 |
| **統一行動裝置控制** | `xyzlcu mobile` 統一封裝 iOS Simulator（`simctl`）與 Android（`adb`），可於 `batch` 中組合使用。 |
| **XYZLCU.app** | 選單列控制中心與全新就緒檢查：一鍵輔助使用/螢幕錄製引導、Finder 定位、1.5 秒自動輪詢、螢幕錄製後一鍵重啟、行內緊急停止恢復，以及一鍵註冊 Codex MCP（自動備份設定並複製 JSON）。 |
| **12 國語言在地化** | 完整支援 `en`、`zh-Hans`、`zh-Hant`、`ja`、`ko`、`de`、`fr`、`es`、`pt-BR`、`it`、`ru`、`ar`（完整 RTL），選單列即時切換免重啟。 |
| **MCP 深度整合** | `xyzlcu-core mcp` 透過 stdio 提供 44 個工具，支援 3 個協定版本；`xyzlcu doctor --mcp` 四層檢查核心程式、握手、`focus_status` 與用戶端註冊。 |
| **版本監控與一鍵升級** | `XYZLCU.app` 背景自動監控 GitHub Releases（啟動後 15 秒與每 6 小時檢查，可切換），支援於選單列、就緒檢查視窗及 CLI（`xyzlcu update` / `xyzlcu upgrade`）一鍵升級，安裝前強制驗證 SHA-256 與 Developer ID（`9GZYHL8TWB`）簽章。 |

## 快速開始

### 1. 安裝或升級（正式版 `v1.1.4`）

從 [GitHub Releases](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.4) 下載 `xyzlcu-v1.1.4-macos-universal.zip` 與 `SHA256SUMS`：

```sh
shasum -a 256 -c SHA256SUMS
unzip xyzlcu-v1.1.4-macos-universal.zip
cd xyzlcu-v1.1.4-macos-universal
./install.sh
xyzlcu --version && xyzlcu --client-version
```

發佈 ZIP 是完整安裝包：包含 `xyzlcu`、`xyzlcu-core` 和完整的通用版選單列應用程式 `XYZLCU.app`（Developer ID Application 正式簽章，Team 9GZYHL8TWB），以及 `install.sh`。執行 `./install.sh` 會同時安裝 `~/.local/bin/xyzlcu` + `xyzlcu-core` 與 `/Applications/XYZLCU.app`，移除舊的 `/Applications/XYZLCU Agent.app` 並啟動選單列應用程式，目標 Mac 無需 Swift/Xcode 編譯。

### 2. 從原始碼編譯安裝

```sh
./build.sh --install
xyzlcu --version
```

### 3. 安裝 `/Applications/XYZLCU.app`（穩定本機簽章）

```sh
AGENT_STAGE="$(mktemp -d /tmp/xyzlcu-agent-XXXXXX)" && rm -rf "$AGENT_STAGE"
(cd Integrations/AgentControlCenter && XYZLCU_AGENT_STABLE=1 ./build.sh "$AGENT_STAGE")
rm -rf "/Applications/XYZLCU.app"
ditto "$AGENT_STAGE/XYZLCU.app" "/Applications/XYZLCU.app"
rm -rf "/Applications/XYZLCU Agent.app"  # remove the legacy bundle name, if present
rm -rf "$AGENT_STAGE"
open "/Applications/XYZLCU.app"
```

### 4. 連接 MCP 並驗證就緒狀態

```sh
codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp
xyzlcu mcp-config
xyzlcu doctor --mcp
```

## 文件導覽

- [Agent 快速入門](../AGENT_QUICKSTART.zh-CN.md) · [English](../AGENT_QUICKSTART.md)
- [使用手冊](../USER_GUIDE.zh-CN.md) · [English](../USER_GUIDE.md)
- [XYZLCU 控制中心](../../Integrations/AgentControlCenter/README.md)
- [MCP Doctor 診斷](../validation/MCP_DOCTOR.md) · [更新日誌](../../CHANGELOG.md) · [安全性](../../SECURITY.md)
