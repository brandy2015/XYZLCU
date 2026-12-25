<div align="center">

# XYZLCU

**高速・バックグラウンド優先の macOS ローカル操作エンジン（CLI + MCP + メニューバー Agent）**

[![Release](https://img.shields.io/badge/release-v1.1.3-2563eb?style=flat-square)](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.3)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal%20(arm64%20%7C%20x86__64)-111827?style=flat-square&logo=apple)](https://github.com/brandy2015/XYZLCU/releases/latest)
[![Swift & C](https://img.shields.io/badge/Swift%20%26%20C-native-F05138?style=flat-square&logo=swift&logoColor=white)](../../Sources/)
[![MCP](https://img.shields.io/badge/MCP-44%20Tools%20%C2%B7%20stdio-10b981?style=flat-square)](../validation/MCP_DOCTOR.md)
[![i18n](https://img.shields.io/badge/i18n-12%20Languages%20%2B%20RTL-6366f1?style=flat-square)](../../Integrations/AgentControlCenter/Resources/)
[![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)](../../LICENSE)

<p>
<a href="../../README.md">English</a> · <a href="../../README.zh-CN.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <strong>日本語</strong> · <a href="README.ko.md">한국어</a> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <a href="README.es.md">Español</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.it.md">Italiano</a> · <a href="README.ru.md">Русский</a> · <a href="README.ar.md">العربية</a>
</p>

</div>

---

**XYZLCU** は、ターミナルや Model Context Protocol（MCP）クライアント（**Codex**、**Claude**、**Cursor** など）から指定した macOS ウィンドウをバックグラウンドで読み取り・操作できるツールです。あなたは別のアプリでマウスやキーボードをそのまま使い続けられます。対応環境：**macOS 13 以降**（Universal `arm64` + `x86_64`）。

## UI プレビュー — `XYZLCU.app` (v1.1.3)

刷新された **XYZLCU** メニューバーコントロールセンターには、ネイティブカード型**準備チェック**ウィンドウ、読み取り専用の権限・MCP 診断、ワンクリック Codex MCP 登録、リアルタイム遅延計測、そして **12 言語ネイティブ対応**（アラビア語 RTL 完全反転対応を含む）の即時切り替え機能を備えています。

<table>
  <tr>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-en.png" alt="XYZLCU Readiness Check (English)" width="100%" /><br />
      <sub><b>English</b> — Readiness Check (All Ready)</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-zh-hans.png" alt="XYZLCU Readiness Check (Chinese)" width="100%" /><br />
      <sub><b>简体中文</b> — 準備チェックとワンクリック設定</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-ar-rtl.png" alt="XYZLCU Readiness Check (Arabic RTL)" width="100%" /><br />
      <sub><b>العربية (RTL)</b> — 完全な右から左レイアウト</sub>
    </td>
  </tr>
</table>

## 主な機能

| 分野 | ハイライト |
| --- | --- |
| **常駐デーモン＆バッチ** | 常駐デーモン（`xyzlcu serve`）、`batch` コマンド一括実行、5 段階の速度プロファイル（`normal` / `fast` / `turbo` / `instant` / `hyper`）。 |
| **バックグラウンド操作** | アクセシビリティ API による非前面 `type` / `key` / `click` / `scroll --background`、最小化ウィンドウの一時復元 `--unminimize-restore` 対応。 |
| **オンデバイス Vision OCR** | Apple Vision を用いたローカル OCR（`ocr`、`find --ocr`、`click --ocr`）。クラウド不要。 |
| **ブラウザ DOM ブリッジ** | オプトイン `dom` ブリッジ（Chrome/Electron のローカル CDP、Safari JavaScript）。 |
| **安全機構＆視覚フィードバック** | 画面収録に映らないオーバーレイ（`sharingType = .none`）、物理マウス操作での自動中断、Esc 2 回押し緊急停止、ループブレーカー、`guide` 読み取り専用モード、`session-scope` 許可リスト＆クリップボード保護、`screenshot --private`、6 段階レイテンシ計測。 |
| **モバイル統合制御** | `xyzlcu mobile` で iOS Simulator（`simctl`）と Android（`adb`）を統一操作（`batch` 内でも利用可能）。 |
| **XYZLCU.app** | 新デザインの準備チェック：アクセシビリティ／画面収録のワンクリック案内、Finder 表示、1.5 秒自動ポーリング、画面収録後の再起動ボタン、緊急停止の即時解除、Codex MCP ワンクリック登録（設定バックアップ＆JSON コピー付き）。 |
| **12 言語ローカライズ** | `en` / `zh-Hans` / `zh-Hant` / `ja` / `ko` / `de` / `fr` / `es` / `pt-BR` / `it` / `ru` / `ar`（RTL）を完全サポート。メニューバーから再起動不要で即時切替。 |
| **MCP 連携** | `xyzlcu-core mcp` が 44 個の stdio ツールを 3 つのプロトコルバージョンで提供。`xyzlcu doctor --mcp` で 4 層診断を実行。 |
| **アップデート監視・ワンクリック更新** | `XYZLCU.app` が GitHub Releases を自動監視（起動15秒後・6時間ごと、切替可）。メニューバー・Readiness 画面・CLI（`xyzlcu update` / `xyzlcu upgrade`）から SHA-256 と Developer ID（`9GZYHL8TWB`）署名を検証してワンクリック更新できます。 |

## クイックスタート

### 1. リリース `v1.1.3` のインストール／更新

[GitHub Releases](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.3) から `xyzlcu-v1.1.3-macos-universal.zip` と `SHA256SUMS` をダウンロード：

```sh
shasum -a 256 -c SHA256SUMS
unzip xyzlcu-v1.1.3-macos-universal.zip
cd xyzlcu-v1.1.3-macos-universal
./install.sh
xyzlcu --version && xyzlcu --client-version
```

リリース ZIP は完全なパッケージです：`xyzlcu`、`xyzlcu-core`、完全版ユニバーサルのメニューバーアプリ `XYZLCU.app`（Developer ID Application で署名、Team 9GZYHL8TWB）、`install.sh` を含みます。`./install.sh` は `~/.local/bin/xyzlcu` + `xyzlcu-core` と `/Applications/XYZLCU.app` を同時にインストールし、旧 `/Applications/XYZLCU Agent.app` を削除してメニューバーアプリを起動します。対象の Mac で Swift/Xcode によるビルドは不要です。

### 2. ソースからビルド

```sh
./build.sh --install
xyzlcu --version
```

### 3. `/Applications/XYZLCU.app` のインストール（安定ローカル署名）

```sh
AGENT_STAGE="$(mktemp -d /tmp/xyzlcu-agent-XXXXXX)" && rm -rf "$AGENT_STAGE"
(cd Integrations/AgentControlCenter && XYZLCU_AGENT_STABLE=1 ./build.sh "$AGENT_STAGE")
rm -rf "/Applications/XYZLCU.app"
ditto "$AGENT_STAGE/XYZLCU.app" "/Applications/XYZLCU.app"
rm -rf "/Applications/XYZLCU Agent.app"  # remove the legacy bundle name, if present
rm -rf "$AGENT_STAGE"
open "/Applications/XYZLCU.app"
```

### 4. MCP 接続と診断

```sh
codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp
xyzlcu mcp-config
xyzlcu doctor --mcp
```

## ドキュメント

- [Agent クイックスタート](../AGENT_QUICKSTART.md) · [ユーザーガイド](../USER_GUIDE.md)
- [XYZLCU コントロールセンター](../../Integrations/AgentControlCenter/README.md)
- [MCP Doctor](../validation/MCP_DOCTOR.md) · [変更履歴](../../CHANGELOG.md) · [セキュリティ](../../SECURITY.md)
