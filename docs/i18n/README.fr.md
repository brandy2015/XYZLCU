<div align="center">

# XYZLCU

**Moteur local macOS rapide et orienté arrière-plan (CLI + MCP + Agent de barre des menus)**

[![Release](https://img.shields.io/badge/release-v1.1.4-2563eb?style=flat-square)](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.4)
[![macOS](https://img.shields.io/badge/macOS-13%2B%20Universal%20(arm64%20%7C%20x86__64)-111827?style=flat-square&logo=apple)](https://github.com/brandy2015/XYZLCU/releases/latest)
[![Swift & C](https://img.shields.io/badge/Swift%20%26%20C-native-F05138?style=flat-square&logo=swift&logoColor=white)](../../Sources/)
[![MCP](https://img.shields.io/badge/MCP-44%20Tools%20%C2%B7%20stdio-10b981?style=flat-square)](../validation/MCP_DOCTOR.md)
[![i18n](https://img.shields.io/badge/i18n-12%20Languages%20%2B%20RTL-6366f1?style=flat-square)](../../Integrations/AgentControlCenter/Resources/)
[![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)](../../LICENSE)

<p>
<a href="../../README.md">English</a> · <a href="../../README.zh-CN.md">简体中文</a> · <a href="README.zh-Hant.md">繁體中文</a> · <a href="README.ja.md">日本語</a> · <a href="README.ko.md">한국어</a> · <a href="README.de.md">Deutsch</a> · <strong>Français</strong> · <a href="README.es.md">Español</a> · <a href="README.pt-BR.md">Português (Brasil)</a> · <a href="README.it.md">Italiano</a> · <a href="README.ru.md">Русский</a> · <a href="README.ar.md">العربية</a>
</p>

</div>

---

**XYZLCU** permet à un terminal ou à un client Model Context Protocol (MCP) — tel que **Codex**, **Claude** ou **Cursor** — d'inspecter et de piloter une fenêtre macOS en arrière-plan pendant que vous continuez à utiliser votre souris et votre clavier dans une autre application. Nécessite **macOS 13+** (Universal `arm64` + `x86_64`).

## Aperçu de l'interface — `XYZLCU.app` (v1.1.4)

Le centre de contrôle **XYZLCU** repensé inclut une fenêtre native **Vérification de disponibilité** en cartes, des diagnostics passifs de permissions et MCP, l'enregistrement Codex MCP en un clic, la télémétrie de latence en direct et **12 langues natives** (dont le miroir arabe RTL complet) avec bascule instantanée depuis la barre des menus.

<table>
  <tr>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-en.png" alt="XYZLCU Readiness Check (English)" width="100%" /><br />
      <sub><b>English</b> — Readiness Check (All Ready)</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-zh-hans.png" alt="XYZLCU Readiness Check (Chinese)" width="100%" /><br />
      <sub><b>简体中文</b> — Vérification & configuration en un clic</sub>
    </td>
    <td align="center" width="33%">
      <img src="../assets/agent-readiness-ar-rtl.png" alt="XYZLCU Readiness Check (Arabic RTL)" width="100%" /><br />
      <sub><b>العربية (RTL)</b> — Mise en page droite-à-gauche complète</sub>
    </td>
  </tr>
</table>

## Fonctionnalités clés

| Domaine | Points forts |
| --- | --- |
| **Daemon & Batch** | Démon résident (`xyzlcu serve`), regroupement `batch` et 5 profils de vitesse (`normal` / `fast` / `turbo` / `instant` / `hyper`). |
| **Contrôle en arrière-plan** | `type`, `key`, `click` et `scroll --background` sans mise au premier plan via les API d'accessibilité, avec option `--unminimize-restore`. |
| **Vision OCR local** | OCR Apple Vision embarqué (`ocr`, `find --ocr`, `click --ocr`), sans aucun cloud. |
| **Pont DOM navigateur** | Pont `dom` optionnel pour Chrome/Electron (CDP local) et Safari JavaScript activé explicitement. |
| **Sécurité & Visuels** | Overlays invisibles à la capture (`sharingType = .none`), interruption automatique si la souris physique intervient, arrêt d'urgence double-Échap, coupe-circuit de boucle, mode lecture seule `guide`, liste blanche `session-scope` et protection du presse-papiers, `screenshot --private` et télémétrie de latence en 6 étapes. |
| **Contrôle mobile unifié** | `xyzlcu mobile` unifiant iOS Simulator (`simctl`) et Android (`adb`), combinable dans `batch`. |
| **XYZLCU.app** | Fenêtre de disponibilité repensée : guidage Accessibilité & Enregistrement d'écran en un clic, affichage dans le Finder, sondage automatique 1,5 s, bouton de relance après autorisation d'enregistrement d'écran, reprise en ligne après arrêt d'urgence et enregistrement Codex MCP en un clic (avec sauvegarde de config et copie JSON). |
| **12 langues (i18n)** | Localisation native complète (`en`, `zh-Hans`, `zh-Hant`, `ja`, `ko`, `de`, `fr`, `es`, `pt-BR`, `it`, `ru`, `ar` RTL) avec bascule instantanée sans redémarrage. |
| **Intégration MCP** | `xyzlcu-core mcp` expose 44 outils stdio sur 3 versions de protocole ; `xyzlcu doctor --mcp` vérifie binaire, handshake, `focus_status` et enregistrement client. |
| **Suivi des mises à jour & mise à niveau** | `XYZLCU.app` surveille automatiquement GitHub Releases (15 s après le lancement puis toutes les 6 h, désactivable) et permet une mise à jour en un clic depuis la barre de menus, la fenêtre Readiness ou le CLI (`xyzlcu update` / `xyzlcu upgrade`), avec vérification SHA-256 et Developer ID (`9GZYHL8TWB`). |

## Démarrage rapide

### 1. Installer ou mettre à jour (version `v1.1.4`)

Téléchargez `xyzlcu-v1.1.4-macos-universal.zip` et `SHA256SUMS` depuis [GitHub Releases](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.4) :

```sh
shasum -a 256 -c SHA256SUMS
unzip xyzlcu-v1.1.4-macos-universal.zip
cd xyzlcu-v1.1.4-macos-universal
./install.sh
xyzlcu --version && xyzlcu --client-version
```

Le ZIP de la version est le paquet complet : `xyzlcu`, `xyzlcu-core` et l'application complète universelle de barre de menus `XYZLCU.app` (signée avec Developer ID Application, équipe 9GZYHL8TWB), ainsi que `install.sh`. `./install.sh` installe `~/.local/bin/xyzlcu` + `xyzlcu-core` et `/Applications/XYZLCU.app`, supprime l'ancien `/Applications/XYZLCU Agent.app` et lance l'application de barre de menus. Aucune compilation Swift/Xcode n'est nécessaire sur le Mac cible.

### 2. Compiler depuis les sources

```sh
./build.sh --install
xyzlcu --version
```

### 3. Installer `/Applications/XYZLCU.app` (signature locale stable)

```sh
AGENT_STAGE="$(mktemp -d /tmp/xyzlcu-agent-XXXXXX)" && rm -rf "$AGENT_STAGE"
(cd Integrations/AgentControlCenter && XYZLCU_AGENT_STABLE=1 ./build.sh "$AGENT_STAGE")
rm -rf "/Applications/XYZLCU.app"
ditto "$AGENT_STAGE/XYZLCU.app" "/Applications/XYZLCU.app"
rm -rf "/Applications/XYZLCU Agent.app"  # remove the legacy bundle name, if present
rm -rf "$AGENT_STAGE"
open "/Applications/XYZLCU.app"
```

### 4. Connecter MCP et vérifier

```sh
codex mcp add xyzlcu -- "$HOME/.local/bin/xyzlcu-core" mcp
xyzlcu mcp-config
xyzlcu doctor --mcp
```

## Documentation

- [Démarrage rapide Agent](../AGENT_QUICKSTART.md) · [Guide utilisateur](../USER_GUIDE.md)
- [Centre de contrôle XYZLCU](../../Integrations/AgentControlCenter/README.md)
- [MCP Doctor](../validation/MCP_DOCTOR.md) · [Journal des modifications](../../CHANGELOG.md) · [Sécurité](../../SECURITY.md)
