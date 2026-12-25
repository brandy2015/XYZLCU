<div align="center">

# XYZLCU

**Быстрый локальный движок управления macOS с приоритетом фоновой работы (CLI + MCP + агент в строке меню)**

[![Release](https://img.shields.io/badge/release-v1.1.4-2563eb?style=flat-square)](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.4)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal%20(arm64%20%7C%20x86__64)-111827?style=flat-square&logo=apple)](https://github.com/brandy2015/XYZLCU/releases/latest)
[![Swift & C](https://img.shields.io/badge/Swift%20%26%20C-native-F05138?style=flat-square&logo=swift&logoColor=white)](../../Sources/)
[![MCP](https://img.shields.io/badge/MCP-44%20Tools%20%C2%B7%20stdio-10b981?style=flat-square)](../validation/MCP_DOCTOR.md)
[![i18n](https://img.shields.io/badge/i18n-12%20Languages%20%2B%20RTL-6366f1?style=flat-square)](../../Integrations/AgentControlCenter/Resources/)
[![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)](../../LICENSE)

<p>
<a href="../../README.md">English</a> · <a href="../../README.zh-CN.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a> · <a href="README.de.md">Deutsch</a> · <a href="README.fr.md">Français</a> · <a href="README.es.md">Español</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.it.md">Italiano</a> · <strong>Русский</strong> · <a href="README.ar.md">العربية</a>
</p>

</div>

---

**XYZLCU** позволяет терминалу или клиенту Model Context Protocol (MCP) — например, **Codex**, **Claude** или **Cursor** — читать и управлять выбранным окном macOS в фоновом режиме, пока вы свободно пользуетесь мышью и клавиатурой в другом приложении. Требуется **macOS 13+** (Universal `arm64` + `x86_64`).

## Обзор интерфейса — `XYZLCU.app` (v1.1.4)

Обновлённый центр управления **XYZLCU** в строке меню включает нативное карточное окно **Проверки готовности**, пассивную диагностику разрешений и MCP, регистрацию Codex MCP в один клик, телеметрию задержек в реальном времени и **12 родных языков** (включая полноценное зеркальное отображение RTL для арабского) с мгновенным переключением.

<table>
  <tr>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-en.png" alt="XYZLCU Readiness Check (English)" width="100%" /><br />
      <sub><b>English</b> — Readiness Check (All Ready)</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-zh-hans.png" alt="XYZLCU Readiness Check (Chinese)" width="100%" /><br />
      <sub><b>简体中文</b> — Проверка готовности и настройка в один клик</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-ar-rtl.png" alt="XYZLCU Readiness Check (Arabic RTL)" width="100%" /><br />
      <sub><b>العربية (RTL)</b> — Полноценная разметка справа налево</sub>
    </td>
  </tr>
</table>

## Основные возможности

| Область | Возможности |
| --- | --- |
| **Демон и пакеты** | Резидентный демон (`xyzlcu serve`), пакетное выполнение `batch` и 5 профилей скорости (`normal` / `fast` / `turbo` / `instant` / `hyper`). |
| **Фоновое управление** | `type`, `key`, `click` и `scroll --background` без вывода окна на передний план через API Универсального доступа, плюс опция `--unminimize-restore`. |
| **Локальный Vision OCR** | Нативный Apple Vision OCR на устройстве (`ocr`, `find --ocr`, `click --ocr`), без облачных сервисов. |
| **DOM-мост браузера** | Опциональный мост `dom` для Chrome/Electron (локальный CDP) и явно включённого Safari JavaScript. |
| **Защита и визуализация** | Невидимые на записи экрана оверлеи (`sharingType = .none`), автоматическая остановка при движении физической мыши, экстренная остановка двойным Esc, защита от циклов, режим только чтения `guide`, белый список `session-scope` и защита буфера обмена, `screenshot --private` и 6-этапная телеметрия задержек. |
| **Мобильное управление** | `xyzlcu mobile` для iOS Simulator (`simctl`) и Android (`adb`), совместим с `batch`. |
| **XYZLCU.app** | Новое окно проверки готовности: пошаговый запрос Универсального доступа и Записи экрана в один клик, показ в Finder, автоопрос каждые 1,5 с, кнопка перезапуска после выдачи Записи экрана, возобновление после экстренной остановки и регистрация Codex MCP в один клик с резервной копией конфига и копированием JSON. |
| **12 языков (i18n)** | Полная локализация (`en`, `zh-Hans`, `zh-Hant`, `ja`, `ko`, `de`, `fr`, `es`, `pt-BR`, `it`, `ru`, `ar` RTL) с мгновенным переключением без перезапуска. |
| **Интеграция MCP** | `xyzlcu-core mcp` предоставляет 44 stdio-инструмента для 3 версий протокола; `xyzlcu doctor --mcp` проверяет бинарный файл, рукопожатие, `focus_status` и регистрацию клиента. |
| **Мониторинг и обновление в один клик** | `XYZLCU.app` автоматически проверяет GitHub Releases (через 15 с после запуска и каждые 6 ч, отключаемо) и поддерживает обновление в один клик из строки меню, окна Readiness и CLI (`xyzlcu update` / `xyzlcu upgrade`) с проверкой SHA-256 и подписи Developer ID (`9GZYHL8TWB`). |

## Быстрый старт

### 1. Установка или обновление (релиз `v1.1.4`)

Скачайте `xyzlcu-v1.1.4-macos-universal.zip` и `SHA256SUMS` со страницы [GitHub Releases](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.4):

```sh
shasum -a 256 -c SHA256SUMS
unzip xyzlcu-v1.1.4-macos-universal.zip
cd xyzlcu-v1.1.4-macos-universal
./install.sh
xyzlcu --version && xyzlcu --client-version
```

ZIP релиза — это полный пакет: `xyzlcu`, `xyzlcu-core` и полное универсальное приложение строки меню `XYZLCU.app` (подпись Developer ID Application, команда 9GZYHL8TWB), а также `install.sh`. `./install.sh` устанавливает `~/.local/bin/xyzlcu` + `xyzlcu-core` и `/Applications/XYZLCU.app`, удаляет старое `/Applications/XYZLCU Agent.app` и запускает приложение строки меню. На целевом Mac не нужна сборка Swift/Xcode.

### 2. Сборка из исходников

```sh
./build.sh --install
xyzlcu --version
```

### 3. Установка `/Applications/XYZLCU.app` (стабильная локальная подпись)

```sh
AGENT_STAGE="$(mktemp -d /tmp/xyzlcu-agent-XXXXXX)" && rm -rf "$AGENT_STAGE"
(cd Integrations/AgentControlCenter && XYZLCU_AGENT_STABLE=1 ./build.sh "$AGENT_STAGE")
rm -rf "/Applications/XYZLCU.app"
ditto "$AGENT_STAGE/XYZLCU.app" "/Applications/XYZLCU.app"
rm -rf "/Applications/XYZLCU Agent.app"  # remove the legacy bundle name, if present
rm -rf "$AGENT_STAGE"
open "/Applications/XYZLCU.app"
```

### 4. Подключение MCP и проверка

```sh
codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp
xyzlcu mcp-config
xyzlcu doctor --mcp
```

## Документация

- [Быстрый старт для агентов](../AGENT_QUICKSTART.md) · [Руководство пользователя](../USER_GUIDE.md)
- [Центр управления XYZLCU](../../Integrations/AgentControlCenter/README.md)
- [MCP Doctor](../validation/MCP_DOCTOR.md) · [История изменений](../../CHANGELOG.md) · [Безопасность](../../SECURITY.md)
