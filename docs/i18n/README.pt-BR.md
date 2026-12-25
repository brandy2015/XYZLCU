<div align="center">

# XYZLCU

**Controle local rápido e em segundo plano para macOS (CLI + MCP + Agente na barra de menus)**

[![Release](https://img.shields.io/badge/release-v1.1.5-2563eb?style=flat-square)](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.5)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal%20(arm64%20%7C%20x86__64)-111827?style=flat-square&logo=apple)](https://github.com/brandy2015/XYZLCU/releases/latest)
[![Swift & C](https://img.shields.io/badge/Swift%20%26%20C-native-F05138?style=flat-square&logo=swift&logoColor=white)](../../Sources/)
[![MCP](https://img.shields.io/badge/MCP-44%20Tools%20%C2%B7%20stdio-10b981?style=flat-square)](../validation/MCP_DOCTOR.md)
[![i18n](https://img.shields.io/badge/i18n-12%20Languages%20%2B%20RTL-6366f1?style=flat-square)](../../Integrations/AgentControlCenter/Resources/)
[![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)](../../LICENSE)

<p>
<a href="../../README.md">English</a> · <a href="../../README.zh-CN.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <a href="README.es.md">Español</a> · <strong>Português (Brasil)</strong> · <a href="README.it.md">Italiano</a> · <a href="README.ru.md">Русский</a> · <a href="README.ar.md">العربية</a>
</p>

</div>

---

O **XYZLCU** permite que um terminal ou cliente Model Context Protocol (MCP) — como **Codex**, **Claude** ou **Cursor** — inspecione e opere uma janela do macOS em segundo plano enquanto você continua usando o mouse e o teclado em outro aplicativo. Requer **macOS 13+** (Universal `arm64` + `x86_64`).

## Prévia da interface — `XYZLCU.app` (v1.1.5)

O redesenhado centro de controle **XYZLCU** na barra de menus traz uma janela nativa de **Verificação de prontidão** baseada em cartões, diagnósticos passivos de permissões e MCP, registro do Codex MCP em um clique, telemetria de latência ao vivo e **12 idiomas nativos** (incluindo espelhamento RTL completo em árabe) com troca instantânea.

<table>
  <tr>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-en.png" alt="XYZLCU Readiness Check (English)" width="100%" /><br />
      <sub><b>English</b> — Readiness Check (All Ready)</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-zh-hans.png" alt="XYZLCU Readiness Check (Chinese)" width="100%" /><br />
      <sub><b>简体中文</b> — Verificação e configuração em um clique</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-ar-rtl.png" alt="XYZLCU Readiness Check (Arabic RTL)" width="100%" /><br />
      <sub><b>العربية (RTL)</b> — Layout completo da direita para a esquerda</sub>
    </td>
  </tr>
</table>

## Recursos principais

| Área | Destaques |
| --- | --- |
| **Daemon e Batch** | Daemon residente (`xyzlcu serve`), agrupamento `batch` e 5 perfis de velocidade (`normal` / `fast` / `turbo` / `instant` / `hyper`). |
| **Controle em segundo plano** | `type`, `key`, `click` e `scroll --background` sem trazer para o primeiro plano via APIs de Acessibilidade, com `--unminimize-restore` opcional. |
| **Vision OCR local** | Apple Vision OCR no dispositivo (`ocr`, `find --ocr`, `click --ocr`), sem dependência de nuvem. |
| **Ponte DOM do navegador** | Ponte `dom` opcional para Chrome/Electron (CDP local) e Safari JavaScript ativado explicitamente. |
| **Segurança e visuais** | Overlays invisíveis a capturas (`sharingType = .none`), interrupção ao mover o mouse físico, parada de emergência com duplo Esc, disjuntor de loop, modo somente leitura `guide`, lista de permissões `session-scope` e proteção da área de transferência, `screenshot --private` e telemetria de latência em 6 etapas. |
| **Controle móvel unificado** | `xyzlcu mobile` integrando iOS Simulator (`simctl`) e Android (`adb`), componível dentro de `batch`. |
| **XYZLCU.app** | Nova janela de prontidão: guia em um clique para Acessibilidade e Gravação de Tela, revelar no Finder, verificação automática a cada 1,5 s, botão de reinício após Gravação de Tela, retomada inline após parada de emergência e registro do Codex MCP em um clique com backup da configuração e cópia JSON. |
| **12 idiomas (i18n)** | Localização nativa completa (`en`, `zh-Hans`, `zh-Hant`, `ja`, `ko`, `de`, `fr`, `es`, `pt-BR`, `it`, `ru`, `ar` RTL) com troca instantânea sem reiniciar. |
| **Integração MCP** | `xyzlcu-core mcp` expõe 44 ferramentas stdio em 3 versões de protocolo; `xyzlcu doctor --mcp` valida binário, handshake, `focus_status` e registro do cliente. |
| **Monitor de atualizações e upgrade** | O `XYZLCU.app` monitora o GitHub Releases automaticamente (15 s após abrir e a cada 6 h, configurável) e oferece upgrade em um clique na barra de menus, janela Readiness e CLI (`xyzlcu update` / `xyzlcu upgrade`) com verificação de SHA-256 e Developer ID (`9GZYHL8TWB`). |

## Início rápido

### 1. Instalar ou atualizar (versão `v1.1.5`)

Baixe `xyzlcu-v1.1.5-macos-universal.zip` e `SHA256SUMS` em [GitHub Releases](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.5):

```sh
shasum -a 256 -c SHA256SUMS
unzip xyzlcu-v1.1.5-macos-universal.zip
cd xyzlcu-v1.1.5-macos-universal
./install.sh
xyzlcu --version && xyzlcu --client-version
```

O ZIP da versão é o pacote completo: `xyzlcu`, `xyzlcu-core` e o aplicativo completo universal da barra de menus `XYZLCU.app` (assinado com Developer ID Application, equipe 9GZYHL8TWB), além de `install.sh`. `./install.sh` instala `~/.local/bin/xyzlcu` + `xyzlcu-core` e `/Applications/XYZLCU.app`, remove o antigo `/Applications/XYZLCU Agent.app` e inicia o aplicativo da barra de menus. Não é necessário compilar com Swift/Xcode no Mac de destino.

### 2. Compilar a partir do código-fonte

```sh
./build.sh --install
xyzlcu --version
```

### 3. Instalar `/Applications/XYZLCU.app` (assinatura local estável)

```sh
AGENT_STAGE="$(mktemp -d /tmp/xyzlcu-agent-XXXXXX)" && rm -rf "$AGENT_STAGE"
(cd Integrations/AgentControlCenter && XYZLCU_AGENT_STABLE=1 ./build.sh "$AGENT_STAGE")
rm -rf "/Applications/XYZLCU.app"
ditto "$AGENT_STAGE/XYZLCU.app" "/Applications/XYZLCU.app"
rm -rf "/Applications/XYZLCU Agent.app"  # remove the legacy bundle name, if present
rm -rf "$AGENT_STAGE"
open "/Applications/XYZLCU.app"
```

### 4. Conectar MCP e verificar

```sh
codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp
xyzlcu mcp-config
xyzlcu doctor --mcp
```

## Documentação

- [Início rápido para agentes](../AGENT_QUICKSTART.md) · [Guia do usuário](../USER_GUIDE.md)
- [Centro de controle XYZLCU](../../Integrations/AgentControlCenter/README.md)
- [MCP Doctor](../validation/MCP_DOCTOR.md) · [Changelog](../../CHANGELOG.md) · [Segurança](../../SECURITY.md)
