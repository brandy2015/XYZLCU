<div align="center">

# XYZLCU

**Schnelle, hintergrundorientierte lokale macOS-Steuerung (CLI + MCP + Menüleisten-Agent)**

[![Release](https://img.shields.io/badge/release-v1.1.5-2563eb?style=flat-square)](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.5)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal%20(arm64%20%7C%20x86__64)-111827?style=flat-square&logo=apple)](https://github.com/brandy2015/XYZLCU/releases/latest)
[![Swift & C](https://img.shields.io/badge/Swift%20%26%20C-native-F05138?style=flat-square&logo=swift&logoColor=white)](../../Sources/)
[![MCP](https://img.shields.io/badge/MCP-44%20Tools%20%C2%B7%20stdio-10b981?style=flat-square)](../validation/MCP_DOCTOR.md)
[![i18n](https://img.shields.io/badge/i18n-12%20Languages%20%2B%20RTL-6366f1?style=flat-square)](../../Integrations/AgentControlCenter/Resources/)
[![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)](../../LICENSE)

<p>
<a href="../../README.md">English</a> · <a href="../../README.zh-CN.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a> · <strong>Deutsch</strong> · <a href="README.fr.md">Français</a> · <a href="README.es.md">Español</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.it.md">Italiano</a> · <a href="README.ru.md">Русский</a> · <a href="README.ar.md">العربية</a>
</p>

</div>

---

Mit **XYZLCU** können Terminals oder Model-Context-Protocol-(MCP)-Clients wie **Codex**, **Claude** oder **Cursor** ein macOS-Fenster im Hintergrund auslesen und steuern, während Sie Maus und Tastatur ungestört in einer anderen App weiterverwenden. Erfordert **macOS 13+** (Universal `arm64` + `x86_64`).

## Oberflächen-Vorschau — `XYZLCU.app` (v1.1.5)

Das neu gestaltete **XYZLCU**-Menüleisten-Kontrollzentrum bietet ein natives kartenbasiertes **Bereitschaftsprüfungs**-Fenster, passive Rechte- & MCP-Diagnose, Ein-Klick-Codex-MCP-Registrierung, Live-Latenzmessung und **12 native Sprachen** (inklusive vollständiger arabischer RTL-Spiegelung) mit sofortigem Wechsel über die Menüleiste.

<table>
  <tr>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-en.png" alt="XYZLCU Bereitschaftsprüfung (Englisch)" width="100%" /><br />
      <sub><b>English</b> — Readiness Check (All Ready)</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-zh-hans.png" alt="XYZLCU Bereitschaftsprüfung (Chinesisch)" width="100%" /><br />
      <sub><b>简体中文</b> — Bereitschaftsprüfung & Ein-Klick-Setup</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-ar-rtl.png" alt="XYZLCU Bereitschaftsprüfung (Arabisch RTL)" width="100%" /><br />
      <sub><b>العربية (RTL)</b> — Vollständiges Rechts-nach-Links-Layout</sub>
    </td>
  </tr>
</table>

## Kernfunktionen

| Bereich | Highlights |
| --- | --- |
| **Daemon & Batch** | Residenter Daemon (`xyzlcu serve`), `batch`-Befehlsbündelung und 5 Geschwindigkeitsprofile (`normal` / `fast` / `turbo` / `instant` / `hyper`). |
| **Hintergrundsteuerung** | Nicht-Vordergrund-`type`, `key`, `click` und `scroll --background` über Bedienungshilfen-APIs sowie optionales `--unminimize-restore`. |
| **Lokales Vision OCR** | Natives Apple Vision OCR (`ocr`, `find --ocr`, `click --ocr`) vollständig auf dem Gerät ohne Cloud-Abhängigkeit. |
| **Browser-DOM-Brücke** | Optionale `dom`-Brücke für Chrome/Electron (lokales CDP) und explizit aktiviertes Safari-JavaScript. |
| **Sicherheit & Overlays** | Aufnahme-unsichtbare Overlays (`sharingType = .none`), Abbruch bei physischer Mausübernahme, Doppel-Esc-Notstopp, Loop-Breaker, `guide`-Nur-Lese-Modus, `session-scope`-Allowlist & Zwischenablageschutz, `screenshot --private` und 6-stufige Latenztelemetrie. |
| **Mobile Steuerung** | `xyzlcu mobile` für iOS Simulator (`simctl`) und Android (`adb`), kombinierbar in `batch`. |
| **XYZLCU.app** | Neu gestaltete Bereitschaftsprüfung: Ein-Klick-Anleitung für Bedienungshilfen & Bildschirmaufnahme, Finder-Anzeige, 1,5-s-Auto-Polling, Neustart-Taste nach Bildschirmaufnahme-Freigabe, Inline-Fortsetzen nach Notstopp sowie Ein-Klick-Codex-MCP-Registrierung mit Konfigurations-Backup & JSON-Kopie. |
| **12 Sprachen (i18n)** | Vollständige Lokalisierung in `en`, `zh-Hans`, `zh-Hant`, `ja`, `ko`, `de`, `fr`, `es`, `pt-BR`, `it`, `ru`, `ar` (RTL) mit Sofortwechsel ohne Neustart. |
| **MCP-Integration** | `xyzlcu-core mcp` stellt 44 stdio-Tools über 3 Protokollversionen bereit; `xyzlcu doctor --mcp` prüft Binärdatei, Handshake, `focus_status` und Client-Registrierung. |
| **Update-Monitor & Ein-Klick-Upgrade** | `XYZLCU.app` prüft GitHub Releases automatisch (15 s nach Start & alle 6 Std., umschaltbar) und bietet Ein-Klick-Upgrades in Menüleiste, Readiness-Fenster und CLI (`xyzlcu update` / `xyzlcu upgrade`) mit strikter SHA-256- und Developer-ID-Prüfung (`9GZYHL8TWB`). |

## Schnellstart

### 1. Release `v1.1.5` installieren oder aktualisieren

Laden Sie `xyzlcu-v1.1.5-macos-universal.zip` und `SHA256SUMS` von [GitHub Releases](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.5) herunter:

```sh
shasum -a 256 -c SHA256SUMS
unzip xyzlcu-v1.1.5-macos-universal.zip
cd xyzlcu-v1.1.5-macos-universal
./install.sh
xyzlcu --version && xyzlcu --client-version
```

Das Release-ZIP ist das vollständige Paket: `xyzlcu`, `xyzlcu-core` und die vollständige universelle Menüleisten-App `XYZLCU.app` (mit Developer ID Application signiert, Team 9GZYHL8TWB) sowie `install.sh`. `./install.sh` installiert `~/.local/bin/xyzlcu` + `xyzlcu-core` und `/Applications/XYZLCU.app`, entfernt ein altes `/Applications/XYZLCU Agent.app` und startet die Menüleisten-App. Auf dem Ziel-Mac ist kein Swift/Xcode-Build nötig.

### 2. Aus dem Quellcode bauen

```sh
./build.sh --install
xyzlcu --version
```

### 3. `/Applications/XYZLCU.app` installieren (stabile lokale Signatur)

```sh
AGENT_STAGE="$(mktemp -d /tmp/xyzlcu-agent-XXXXXX)" && rm -rf "$AGENT_STAGE"
(cd Integrations/AgentControlCenter && XYZLCU_AGENT_STABLE=1 ./build.sh "$AGENT_STAGE")
rm -rf "/Applications/XYZLCU.app"
ditto "$AGENT_STAGE/XYZLCU.app" "/Applications/XYZLCU.app"
rm -rf "/Applications/XYZLCU Agent.app"  # remove the legacy bundle name, if present
rm -rf "$AGENT_STAGE"
open "/Applications/XYZLCU.app"
```

### 4. MCP verbinden & prüfen

```sh
codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp
xyzlcu mcp-config
xyzlcu doctor --mcp
```

## Dokumentation

- [Agent-Schnellstart](../AGENT_QUICKSTART.md) · [Benutzerhandbuch](../USER_GUIDE.md)
- [XYZLCU Kontrollzentrum](../../Integrations/AgentControlCenter/README.md)
- [MCP Doctor](../validation/MCP_DOCTOR.md) · [Änderungsprotokoll](../../CHANGELOG.md) · [Sicherheit](../../SECURITY.md)
