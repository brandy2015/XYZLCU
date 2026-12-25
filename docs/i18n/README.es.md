<div align="center">

# XYZLCU

**Control local rápido y en segundo plano para macOS (CLI + MCP + Agente en la barra de menús)**

[![Release](https://img.shields.io/badge/release-v1.1.5-2563eb?style=flat-square)](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.5)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal%20(arm64%20%7C%20x86__64)-111827?style=flat-square&logo=apple)](https://github.com/brandy2015/XYZLCU/releases/latest)
[![Swift & C](https://img.shields.io/badge/Swift%20%26%20C-native-F05138?style=flat-square&logo=swift&logoColor=white)](../../Sources/)
[![MCP](https://img.shields.io/badge/MCP-44%20Tools%20%C2%B7%20stdio-10b981?style=flat-square)](../validation/MCP_DOCTOR.md)
[![i18n](https://img.shields.io/badge/i18n-12%20Languages%20%2B%20RTL-6366f1?style=flat-square)](../../Integrations/AgentControlCenter/Resources/)
[![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)](../../LICENSE)

<p>
<a href="../../README.md">English</a> · <a href="../../README.zh-CN.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <strong>Español</strong> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.it.md">Italiano</a> · <a href="README.ru.md">Русский</a> · <a href="README.ar.md">العربية</a>
</p>

</div>

---

**XYZLCU** permite que una terminal o un cliente Model Context Protocol (MCP) —como **Codex**, **Claude** o **Cursor**— inspeccione y opere una ventana de macOS en segundo plano mientras sigues usando el ratón y el teclado en otra aplicación. Requiere **macOS 13+** (Universal `arm64` + `x86_64`).

## Vista previa de la interfaz — `XYZLCU.app` (v1.1.5)

El rediseñado centro de control **XYZLCU** en la barra de menús incluye una ventana nativa de **Comprobación de disponibilidad** con tarjetas, diagnósticos pasivos de permisos y MCP, registro de Codex MCP en un clic, telemetría de latencia en vivo y **12 idiomas nativos** (incluyendo soporte RTL completo para árabe) con cambio instantáneo.

<table>
  <tr>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-en.png" alt="XYZLCU Readiness Check (English)" width="100%" /><br />
      <sub><b>English</b> — Readiness Check (All Ready)</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-zh-hans.png" alt="XYZLCU Readiness Check (Chinese)" width="100%" /><br />
      <sub><b>简体中文</b> — Comprobación y configuración en un clic</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-ar-rtl.png" alt="XYZLCU Readiness Check (Arabic RTL)" width="100%" /><br />
      <sub><b>العربية (RTL)</b> — Diseño completo de derecha a izquierda</sub>
    </td>
  </tr>
</table>

## Capacidades principales

| Área | Aspectos destacados |
| --- | --- |
| **Daemon y Batch** | Demonio residente (`xyzlcu serve`), agrupación `batch` y 5 perfiles de velocidad (`normal` / `fast` / `turbo` / `instant` / `hyper`). |
| **Control en segundo plano** | `type`, `key`, `click` y `scroll --background` sin primer plano mediante APIs de Accesibilidad, con `--unminimize-restore` opcional. |
| **Vision OCR local** | Apple Vision OCR en el dispositivo (`ocr`, `find --ocr`, `click --ocr`), sin depender de la nube. |
| **Puente DOM del navegador** | Puente `dom` opcional para Chrome/Electron (CDP local) y Safari JavaScript habilitado explícitamente. |
| **Seguridad y visuales** | Capas invisibles en capturas (`sharingType = .none`), interrupción automática al mover el ratón físico, parada de emergencia con doble Esc, corta-bucles, modo solo lectura `guide`, lista blanca `session-scope` y protección del portapapeles, `screenshot --private` y telemetría de latencia en 6 fases. |
| **Control móvil unificado** | `xyzlcu mobile` integrando iOS Simulator (`simctl`) y Android (`adb`), utilizable dentro de `batch`. |
| **XYZLCU.app** | Nueva interfaz de disponibilidad: guía de Accesibilidad y Grabación de pantalla en un clic, mostrar en Finder, comprobación automática cada 1,5 s, botón de reinicio tras conceder Grabación de pantalla, reanudación en línea tras parada de emergencia y registro de Codex MCP en un clic con copia de seguridad y copia JSON. |
| **12 idiomas (i18n)** | Localización nativa completa (`en`, `zh-Hans`, `zh-Hant`, `ja`, `ko`, `de`, `fr`, `es`, `pt-BR`, `it`, `ru`, `ar` RTL) con cambio instantáneo sin reiniciar. |
| **Integración MCP** | `xyzlcu-core mcp` expone 44 herramientas stdio en 3 versiones de protocolo; `xyzlcu doctor --mcp` valida binario, handshake, `focus_status` y registro del cliente. |
| **Monitor de actualizaciones y actualización** | `XYZLCU.app` comprueba GitHub Releases automáticamente (15 s tras iniciar y cada 6 h, conmutable) y permite actualizar en un clic desde la barra de menús, Readiness o CLI (`xyzlcu update` / `xyzlcu upgrade`), verificando SHA-256 y Developer ID (`9GZYHL8TWB`). |

## Inicio rápido

### 1. Instalar o actualizar (versión `v1.1.5`)

Descarga `xyzlcu-v1.1.5-macos-universal.zip` y `SHA256SUMS` desde [GitHub Releases](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.5):

```sh
shasum -a 256 -c SHA256SUMS
unzip xyzlcu-v1.1.5-macos-universal.zip
cd xyzlcu-v1.1.5-macos-universal
./install.sh
xyzlcu --version && xyzlcu --client-version
```

El ZIP de la versión es el paquete completo: `xyzlcu`, `xyzlcu-core` y la aplicación completa universal de barra de menús `XYZLCU.app` (firmada con Developer ID Application, equipo 9GZYHL8TWB), además de `install.sh`. `./install.sh` instala `~/.local/bin/xyzlcu` + `xyzlcu-core` y `/Applications/XYZLCU.app`, elimina el antiguo `/Applications/XYZLCU Agent.app` e inicia la aplicación de barra de menús. No se necesita compilar con Swift/Xcode en el Mac de destino.

### 2. Compilar desde el código fuente

```sh
./build.sh --install
xyzlcu --version
```

### 3. Instalar `/Applications/XYZLCU.app` (firma local estable)

```sh
AGENT_STAGE="$(mktemp -d /tmp/xyzlcu-agent-XXXXXX)" && rm -rf "$AGENT_STAGE"
(cd Integrations/AgentControlCenter && XYZLCU_AGENT_STABLE=1 ./build.sh "$AGENT_STAGE")
rm -rf "/Applications/XYZLCU.app"
ditto "$AGENT_STAGE/XYZLCU.app" "/Applications/XYZLCU.app"
rm -rf "/Applications/XYZLCU Agent.app"  # remove the legacy bundle name, if present
rm -rf "$AGENT_STAGE"
open "/Applications/XYZLCU.app"
```

### 4. Conectar MCP y verificar

```sh
codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp
xyzlcu mcp-config
xyzlcu doctor --mcp
```

## Documentación

- [Guía rápida para agentes](../AGENT_QUICKSTART.md) · [Guía de usuario](../USER_GUIDE.md)
- [Centro de control XYZLCU](../../Integrations/AgentControlCenter/README.md)
- [MCP Doctor](../validation/MCP_DOCTOR.md) · [Registro de cambios](../../CHANGELOG.md) · [Seguridad](../../SECURITY.md)
