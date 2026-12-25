#!/bin/bash
# Install the complete XYZLCU release package from an extracted release archive
# (or from a source checkout that has already been built):
#   ~/.local/bin/xyzlcu + ~/.local/bin/xyzlcu-core   (paired, rollback-capable installer)
#   /Applications/XYZLCU.app                        (menu-bar control center)
# No Swift/Xcode compilation is needed on the target Mac.
#
# Usage (inside the extracted xyzlcu-vX.Y.Z-macos-universal directory):
#   ./install.sh
# Options (environment):
#   XYZLCU_BIN_DIR=/path          install the CLI pair elsewhere (default ~/.local/bin)
#   XYZLCU_APP_DIR=/path          install the app elsewhere (default /Applications)
#   XYZLCU_SKIP_APP=1             install only the CLI pair
#   XYZLCU_NO_LAUNCH=1            do not launch XYZLCU.app after installing
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="${XYZLCU_BIN_DIR:-$HOME/.local/bin}"
APP_DIR="${XYZLCU_APP_DIR:-/Applications}"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "install.sh: XYZLCU requires macOS." >&2
  exit 1
fi

# Locate the payload: next to this script (release archive) or in build/ (checkout).
PAYLOAD=""
for candidate in "$HERE" "$HERE/.." "$HERE/build"; do
  if [[ -x "$candidate/xyzlcu" && -x "$candidate/xyzlcu-core" ]]; then
    PAYLOAD="$(cd "$candidate" && pwd)"
    break
  fi
done
if [[ -z "$PAYLOAD" ]]; then
  echo "install.sh: xyzlcu and xyzlcu-core not found next to install.sh (run ./build.sh first in a checkout)." >&2
  exit 1
fi

INSTALLER=""
for candidate in "$PAYLOAD/install_pair.py" "$HERE/install_pair.py" "$HERE/scripts/install_pair.py" "$HERE/../scripts/install_pair.py"; do
  if [[ -f "$candidate" ]]; then INSTALLER="$candidate"; break; fi
done
if [[ -z "$INSTALLER" ]]; then
  echo "install.sh: install_pair.py not found." >&2
  exit 1
fi

echo "==> Installing xyzlcu + xyzlcu-core into $BIN_DIR"
python3 "$INSTALLER" --from-build "$PAYLOAD" --bin-dir "$BIN_DIR"

if [[ "${XYZLCU_SKIP_APP:-}" == "1" ]]; then
  echo "==> XYZLCU_SKIP_APP=1: skipping the menu-bar app."
else
  APP_SRC="$PAYLOAD/XYZLCU.app"
  if [[ ! -d "$APP_SRC" && -d "$HERE/Integrations/AgentControlCenter/build/XYZLCU.app" ]]; then
    APP_SRC="$HERE/Integrations/AgentControlCenter/build/XYZLCU.app"
  fi
  if [[ ! -d "$APP_SRC" ]]; then
    echo "install.sh: XYZLCU.app not found in $PAYLOAD; the release archive is incomplete." >&2
    exit 1
  fi
  codesign --verify --deep --strict "$APP_SRC"

  echo "==> Installing the menu-bar app into $APP_DIR/XYZLCU.app"
  mkdir -p "$APP_DIR"
  # Quit a running menu-bar app (current or legacy bundle name) before replacing it.
  # Ask only the app installed at the destination to quit (by bundle path, so a
  # copy running elsewhere is untouched); fall back to terminating that process.
  for bundle in "$APP_DIR/XYZLCU.app" "$APP_DIR/XYZLCU Agent.app"; do
    if pgrep -f "$bundle/Contents/MacOS/XYZLCUAgent" >/dev/null 2>&1; then
      osascript -e "tell application \"$bundle\" to quit" >/dev/null 2>&1 || true
    fi
  done
  sleep 1
  pkill -f "$APP_DIR/XYZLCU.app/Contents/MacOS/XYZLCUAgent" >/dev/null 2>&1 || true
  pkill -f "$APP_DIR/XYZLCU Agent.app/Contents/MacOS/XYZLCUAgent" >/dev/null 2>&1 || true
  sleep 1
  rm -rf "$APP_DIR/XYZLCU.app"
  ditto "$APP_SRC" "$APP_DIR/XYZLCU.app"
  rm -rf "$APP_DIR/XYZLCU Agent.app"   # remove the legacy bundle name, if present
  xattr -dr com.apple.quarantine "$APP_DIR/XYZLCU.app" 2>/dev/null || true
  codesign --verify --deep --strict "$APP_DIR/XYZLCU.app"
  if [[ "${XYZLCU_NO_LAUNCH:-}" != "1" ]]; then
    open "$APP_DIR/XYZLCU.app"
  fi
fi

# Sweep legacy XYZLCU leftovers (macctl alias, versioned xyzlcu-* binaries,
# ~/.local/lib/xyzlcu old versions, .xyzlcu-install/saved-* backups, the legacy
# "XYZLCU Agent.app" bundle and old scratch screenshots). Never fails the install.
if [[ "[$]{XYZLCU_SKIP_LEGACY_CLEANUP:-}" != "1" && -x "$BIN_DIR/xyzlcu" ]]; then
  if XYZLCU_DAEMON=0 "$BIN_DIR/xyzlcu" cache clean --json >/dev/null 2>&1; then
    echo "==> Removed legacy XYZLCU leftovers and caches (xyzlcu cache clean)."
  fi
fi

echo "==> Installed:"
# Read versions without contacting (or restarting) any resident daemon.
XYZLCU_DAEMON=0 "$BIN_DIR/xyzlcu" --client-version || true
XYZLCU_DAEMON=0 "$BIN_DIR/xyzlcu-core" --version || true
if [[ "${XYZLCU_SKIP_APP:-}" != "1" ]]; then
  echo "    $APP_DIR/XYZLCU.app $(defaults read "$APP_DIR/XYZLCU.app/Contents/Info.plist" CFBundleShortVersionString)"
fi
case ":$PATH:" in
  *":$BIN_DIR:"*) ;;
  *) echo "Note: $BIN_DIR is not on PATH; add it, e.g. export PATH=\"$BIN_DIR:\$PATH\"" ;;
esac
