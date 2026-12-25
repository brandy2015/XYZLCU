<div align="center">

# XYZLCU

**빠르고 백그라운드 우선인 macOS 로컬 컴퓨터 제어 엔진 (CLI + MCP + 메뉴 막대 Agent)**

[![Release](https://img.shields.io/badge/release-v1.1.5-2563eb?style=flat-square)](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.5)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal%20(arm64%20%7C%20x86__64)-111827?style=flat-square&logo=apple)](https://github.com/brandy2015/XYZLCU/releases/latest)
[![Swift & C](https://img.shields.io/badge/Swift%20%26%20C-native-F05138?style=flat-square&logo=swift&logoColor=white)](../../Sources/)
[![MCP](https://img.shields.io/badge/MCP-44%20Tools%20%C2%B7%20stdio-10b981?style=flat-square)](../validation/MCP_DOCTOR.md)
[![i18n](https://img.shields.io/badge/i18n-12%20Languages%20%2B%20RTL-6366f1?style=flat-square)](../../Integrations/AgentControlCenter/Resources/)
[![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)](../../LICENSE)

<p>
<a href="../../README.md">English</a> · <a href="../../README.zh-CN.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.ja.md">日本語</a> · <strong>한국어</strong> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <a href="README.es.md">Español</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.it.md">Italiano</a> · <a href="README.ru.md">Русский</a> · <a href="README.ar.md">العربية</a>
</p>

</div>

---

**XYZLCU**를 사용하면 터미널 또는 Model Context Protocol(MCP) 클라이언트(**Codex**, **Claude**, **Cursor** 등)가 사용자가 다른 앱에서 마우스와 키보드를 계속 사용하는 동안 지정된 macOS 창을 백그라운드에서 읽고 제어할 수 있습니다. **macOS 13+** (Universal `arm64` + `x86_64`) 지원.

## UI 미리보기 — `XYZLCU.app` (v1.1.5)

새롭게 디자인된 **XYZLCU** 메뉴 막대 제어 센터는 네이티브 카드형 **준비 상태 확인** 창, 읽기 전용 권한 및 MCP 진단, 원클릭 Codex MCP 등록, 실시간 지연 시간 측정, 그리고 **12개 언어 네이티브 현지화**(아랍어 RTL 완전 반전 포함)와 메뉴 막대 즉시 전환 기능을 제공합니다.

<table>
  <tr>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-en.png" alt="XYZLCU Readiness Check (English)" width="100%" /><br />
      <sub><b>English</b> — Readiness Check (All Ready)</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-zh-hans.png" alt="XYZLCU Readiness Check (Chinese)" width="100%" /><br />
      <sub><b>简体中文</b> — 준비 상태 확인 및 원클릭 설정</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-ar-rtl.png" alt="XYZLCU Readiness Check (Arabic RTL)" width="100%" /><br />
      <sub><b>العربية (RTL)</b> — 완전한 오른쪽에서 왼쪽 레이아웃</sub>
    </td>
  </tr>
</table>

## 핵심 기능

| 영역 | 주요 내용 |
| --- | --- |
| **상주 데몬 & 배치** | 상주 데몬(`xyzlcu serve`), `batch` 명령 일괄 실행, 5단계 속도 프로필(`normal` / `fast` / `turbo` / `instant` / `hyper`). |
| **백그라운드 제어** | 손쉬운 사용 API 기반 비전면 `type` / `key` / `click` / `scroll --background` 및 선택적 `--unminimize-restore`. |
| **온디바이스 Vision OCR** | 클라우드 없이 동작하는 Apple Vision 네이티브 OCR(`ocr`, `find --ocr`, `click --ocr`). |
| **브라우저 DOM 브리지** | 선택형 `dom` 브리지 — Chrome/Electron(로컬 CDP) 및 Safari JavaScript 지원. |
| **안전 가드 & 시각화** | 화면 캡처에 보이지 않는 오버레이(`sharingType = .none`), 물리 마우스 개입 시 자동 중단, Esc 두 번 긴급 정지, 루프 차단기, `guide` 읽기 전용 모드, `session-scope` 허용 목록 및 클립보드 보호, `screenshot --private`, 6단계 지연 시간 계측. |
| **통합 모바일 제어** | `xyzlcu mobile`로 iOS Simulator(`simctl`)와 Android(`adb`) 통합 제어(`batch` 조합 지원). |
| **XYZLCU.app** | 새로운 준비 상태 확인 UI: 원클릭 손쉬운 사용/화면 기록 안내, Finder 표시, 1.5초 자동 폴링, 화면 기록 후 재실행 버튼, 긴급 정지 인라인 해제, 원클릭 Codex MCP 등록(설정 백업 및 JSON 복사 포함). |
| **12개 언어 현지화** | `en`, `zh-Hans`, `zh-Hant`, `ja`, `ko`, `de`, `fr`, `es`, `pt-BR`, `it`, `ru`, `ar`(RTL) 완벽 지원 및 재시작 없는 즉시 전환. |
| **MCP 통합** | `xyzlcu-core mcp`가 3개 프로토콜 버전으로 44개 stdio 도구를 제공하며 `xyzlcu doctor --mcp`로 4계층 진단을 수행합니다. |
| **업데이트 모니터링 및 원클릭 업그레이드** | `XYZLCU.app`이 GitHub Releases를 자동 확인(실행 15초 후·6시간마다, 전환 가능)하며, 메뉴 막대·Readiness 창·CLI(`xyzlcu update` / `xyzlcu upgrade`)에서 SHA-256과 Developer ID(`9GZYHL8TWB`) 서명을 검증한 뒤 원클릭으로 업그레이드합니다. |

## 빠른 시작

### 1. 릴리스 `v1.1.5` 설치 또는 업그레이드

[GitHub Releases](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.5)에서 `xyzlcu-v1.1.5-macos-universal.zip`과 `SHA256SUMS`를 다운로드하세요:

```sh
shasum -a 256 -c SHA256SUMS
unzip xyzlcu-v1.1.5-macos-universal.zip
cd xyzlcu-v1.1.5-macos-universal
./install.sh
xyzlcu --version && xyzlcu --client-version
```

릴리스 ZIP은 전체 패키지입니다: `xyzlcu`, `xyzlcu-core`, 완전한 유니버설 메뉴 막대 앱 `XYZLCU.app`(Developer ID Application으로 서명, Team 9GZYHL8TWB), `install.sh`를 포함합니다. `./install.sh`는 `~/.local/bin/xyzlcu` + `xyzlcu-core`와 `/Applications/XYZLCU.app`을 함께 설치하고, 이전 `/Applications/XYZLCU Agent.app`을 제거한 뒤 메뉴 막대 앱을 실행합니다. 대상 Mac에서 Swift/Xcode 빌드가 필요 없습니다.

### 2. 소스에서 빌드

```sh
./build.sh --install
xyzlcu --version
```

### 3. `/Applications/XYZLCU.app` 설치 (안정적 로컬 서명)

```sh
AGENT_STAGE="$(mktemp -d /tmp/xyzlcu-agent-XXXXXX)" && rm -rf "$AGENT_STAGE"
(cd Integrations/AgentControlCenter && XYZLCU_AGENT_STABLE=1 ./build.sh "$AGENT_STAGE")
rm -rf "/Applications/XYZLCU.app"
ditto "$AGENT_STAGE/XYZLCU.app" "/Applications/XYZLCU.app"
rm -rf "/Applications/XYZLCU Agent.app"  # remove the legacy bundle name, if present
rm -rf "$AGENT_STAGE"
open "/Applications/XYZLCU.app"
```

### 4. MCP 연결 및 확인

```sh
codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp
xyzlcu mcp-config
xyzlcu doctor --mcp
```

## 문서

- [Agent 빠른 시작](../AGENT_QUICKSTART.md) · [사용자 가이드](../USER_GUIDE.md)
- [XYZLCU 제어 센터](../../Integrations/AgentControlCenter/README.md)
- [MCP Doctor](../validation/MCP_DOCTOR.md) · [변경 로그](../../CHANGELOG.md) · [보안](../../SECURITY.md)
