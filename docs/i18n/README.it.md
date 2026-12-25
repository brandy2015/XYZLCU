<div align="center">

# XYZLCU

**Motore locale macOS veloce e orientato al background (CLI + MCP + Agent nella barra dei menu)**

[![Release](https://img.shields.io/badge/release-v1.1.3-2563eb?style=flat-square)](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.3)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal%20(arm64%20%7C%20x86__64)-111827?style=flat-square&logo=apple)](https://github.com/brandy2015/XYZLCU/releases/latest)
[![Swift & C](https://img.shields.io/badge/Swift%20%26%20C-native-F05138?style=flat-square&logo=swift&logoColor=white)](../../Sources/)
[![MCP](https://img.shields.io/badge/MCP-44%20Tools%20%C2%B7%20stdio-10b981?style=flat-square)](../validation/MCP_DOCTOR.md)
[![i18n](https://img.shields.io/badge/i18n-12%20Languages%20%2B%20RTL-6366f1?style=flat-square)](../../Integrations/AgentControlCenter/Resources/)
[![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)](../../LICENSE)

<p>
<a href="../../README.md">English</a> · <a href="../../README.zh-CN.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <a href="README.es.md">Español</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <strong>Italiano</strong> · <a href="README.ru.md">Русский</a> · <a href="README.ar.md">العربية</a>
</p>

</div>

---

**XYZLCU** consente a un terminale o a un client Model Context Protocol (MCP) — come **Codex**, **Claude** o **Cursor** — di leggere e controllare una finestra macOS in background mentre continui a usare mouse e tastiera in un'altra app. Richiede **macOS 13+** (Universal `arm64` + `x86_64`).

## Anteprima interfaccia — `XYZLCU.app` (v1.1.3)

Il rinnovato centro di controllo **XYZLCU** nella barra dei menu offre una finestra nativa **Verifica di prontezza** a schede, diagnostica passiva di permessi e MCP, registrazione Codex MCP in un clic, telemetria di latenza in tempo reale e **12 lingue native** (incluso il mirroring RTL completo per l'arabo) con cambio istantaneo.

<table>
  <tr>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-en.png" alt="XYZLCU Readiness Check (English)" width="100%" /><br />
      <sub><b>English</b> — Readiness Check (All Ready)</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-zh-hans.png" alt="XYZLCU Readiness Check (Chinese)" width="100%" /><br />
      <sub><b>简体中文</b> — Verifica e configurazione in un clic</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-ar-rtl.png" alt="XYZLCU Readiness Check (Arabic RTL)" width="100%" /><br />
      <sub><b>العربية (RTL)</b> — Layout completo da destra a sinistra</sub>
    </td>
  </tr>
</table>

## Funzionalità principali

| Area | Punti di forza |
| --- | --- |
| **Daemon & Batch** | Demone residente (`xyzlcu serve`), raggruppamento `batch` e 5 profili di velocità (`normal` / `fast` / `turbo` / `instant` / `hyper`). |
| **Controllo in background** | `type`, `key`, `click` e `scroll --background` senza portare in primo piano tramite API di Accessibilità, più `--unminimize-restore` opzionale. |
| **Vision OCR locale** | Apple Vision OCR sul dispositivo (`ocr`, `find --ocr`, `click --ocr`), senza dipendenza dal cloud. |
| **Bridge DOM browser** | Bridge `dom` opzionale per Chrome/Electron (CDP locale) e Safari JavaScript abilitato esplicitamente. |
| **Sicurezza e visualizzazione** | Overlay invisibili alle catture (`sharingType = .none`), interruzione al movimento del mouse fisico, arresto di emergenza con doppio Esc, interruttore di loop, modalità sola lettura `guide`, allowlist `session-scope` e protezione degli appunti, `screenshot --private` e telemetria di latenza in 6 fasi. |
| **Controllo mobile unificato** | `xyzlcu mobile` per iOS Simulator (`simctl`) e Android (`adb`), utilizzabile dentro `batch`. |
| **XYZLCU.app** | Nuova finestra di prontezza: guida in un clic per Accessibilità e Registrazione schermo, mostra nel Finder, polling automatico ogni 1,5 s, pulsante di riavvio dopo Registrazione schermo, ripresa inline dopo arresto di emergenza e registrazione Codex MCP in un clic con backup configurazione e copia JSON. |
| **12 lingue (i18n)** | Localizzazione nativa completa (`en`, `zh-Hans`, `zh-Hant`, `ja`, `ko`, `de`, `fr`, `es`, `pt-BR`, `it`, `ru`, `ar` RTL) con cambio istantaneo senza riavvio. |
| **Integrazione MCP** | `xyzlcu-core mcp` espone 44 strumenti stdio su 3 versioni di protocollo; `xyzlcu doctor --mcp` verifica binario, handshake, `focus_status` e registrazione client. |
| **Monitoraggio e aggiornamento rapido** | `XYZLCU.app` controlla automaticamente GitHub Releases (15 s dopo l'avvio e ogni 6 ore, attivabile/disattivabile) e consente l'aggiornamento con un clic da barra dei menu, finestra Readiness o CLI (`xyzlcu update` / `xyzlcu upgrade`) con verifica SHA-256 e Developer ID (`9GZYHL8TWB`). |

## Avvio rapido

### 1. Installa o aggiorna (release `v1.1.3`)

Scarica `xyzlcu-v1.1.3-macos-universal.zip` e `SHA256SUMS` da [GitHub Releases](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.3):

```sh
shasum -a 256 -c SHA256SUMS
unzip xyzlcu-v1.1.3-macos-universal.zip
cd xyzlcu-v1.1.3-macos-universal
./install.sh
xyzlcu --version && xyzlcu --client-version
```

Lo ZIP della release è il pacchetto completo: `xyzlcu`, `xyzlcu-core` e l'app completa universale della barra dei menu `XYZLCU.app` (firmata con Developer ID Application, team 9GZYHL8TWB), oltre a `install.sh`. `./install.sh` installa `~/.local/bin/xyzlcu` + `xyzlcu-core` e `/Applications/XYZLCU.app`, rimuove il vecchio `/Applications/XYZLCU Agent.app` e avvia l'app della barra dei menu. Sul Mac di destinazione non serve compilare con Swift/Xcode.

### 2. Compila dai sorgenti

```sh
./build.sh --install
xyzlcu --version
```

### 3. Installa `/Applications/XYZLCU.app` (firma locale stabile)

```sh
AGENT_STAGE="$(mktemp -d /tmp/xyzlcu-agent-XXXXXX)" && rm -rf "$AGENT_STAGE"
(cd Integrations/AgentControlCenter && XYZLCU_AGENT_STABLE=1 ./build.sh "$AGENT_STAGE")
rm -rf "/Applications/XYZLCU.app"
ditto "$AGENT_STAGE/XYZLCU.app" "/Applications/XYZLCU.app"
rm -rf "/Applications/XYZLCU Agent.app"  # remove the legacy bundle name, if present
rm -rf "$AGENT_STAGE"
open "/Applications/XYZLCU.app"
```

### 4. Collega MCP e verifica

```sh
codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp
xyzlcu mcp-config
xyzlcu doctor --mcp
```

## Documentazione

- [Avvio rapido Agent](../AGENT_QUICKSTART.md) · [Guida utente](../USER_GUIDE.md)
- [Centro di controllo XYZLCU](../../Integrations/AgentControlCenter/README.md)
- [MCP Doctor](../validation/MCP_DOCTOR.md) · [Changelog](../../CHANGELOG.md) · [Sicurezza](../../SECURITY.md)
