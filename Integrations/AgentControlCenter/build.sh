#!/bin/bash
# Build the separately signed development Agent control center.
# Usage:
#   XYZLCU_AGENT_SIGN_IDENTITY='<identity or SHA-1>' ./build.sh /absolute/new/output
#   XYZLCU_AGENT_STABLE=1 ./build.sh /absolute/new/output
#   XYZLCU_AGENT_ADHOC=1 ./build.sh /absolute/new/output
# XYZLCU_AGENT_ADHOC=1 signs ad-hoc for portable GitHub Release archives only;
# a local install should keep XYZLCU_AGENT_STABLE=1 so privacy grants persist.
set -euo pipefail
cd "$(dirname "$0")"
if [[ $# -ne 1 || "$1" != /* ]]; then
  echo "usage: ./build.sh /absolute/new/output-directory" >&2
  exit 2
fi
if [[ -e "$1" ]]; then
  echo "Refusing existing output." >&2
  exit 2
fi
ROOT="$(cd ../.. && pwd)"
IDENTITY="${XYZLCU_AGENT_SIGN_IDENTITY:-}"
SIGN_ARGS=()
if [[ "${XYZLCU_AGENT_ADHOC:-}" == "1" ]]; then
  if [[ "${XYZLCU_AGENT_STABLE:-}" == "1" || -n "$IDENTITY" ]]; then
    echo "XYZLCU_AGENT_ADHOC=1 cannot be combined with a stable or explicit identity." >&2
    exit 2
  fi
  IDENTITY="-"
elif [[ "${XYZLCU_AGENT_STABLE:-}" == "1" ]]; then
  IDENTITY="$("$ROOT/scripts/local-identity.sh")"
  SIGN_ARGS=(--keychain "$HOME/Library/Keychains/xyzlcu-signing.keychain-db")
fi
: "${IDENTITY:?Set XYZLCU_AGENT_SIGN_IDENTITY or XYZLCU_AGENT_STABLE=1}"
if [[ "$IDENTITY" == "-" && "${XYZLCU_AGENT_ADHOC:-}" != "1" ]]; then
  echo "Refusing ad-hoc signing for the Agent control center." >&2
  exit 2
fi
out="$1"
mkdir -m 700 "$out"
app="$out/XYZLCU.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
for lproj in Resources/*.lproj; do
  cp -R "$lproj" "$app/Contents/Resources/"
  plutil -lint "$app/Contents/Resources/$(basename "$lproj")/Localizable.strings"
done
PROOF=(
  "$ROOT/Sources/IdentityProof/CompactElementContract.swift"
  "$ROOT/Sources/IdentityProof/ActionPreviewPolicy.swift"
  "$ROOT/Sources/IdentityProof/EmergencyStopPolicy.swift"
  "$ROOT/Sources/IdentityProof/SpeedProfile.swift"
  "$ROOT/Sources/IdentityProof/AgentControlCenterState.swift"
  "$ROOT/Sources/IdentityProof/AgentControlMenuPresentation.swift"
  "$ROOT/Sources/IdentityProof/AgentReadiness.swift"
  "$ROOT/Sources/IdentityProof/GuideSessionPolicy.swift"
  "$ROOT/Sources/IdentityProof/GuideModeState.swift"
  "$ROOT/Sources/IdentityProof/SessionScopePolicy.swift"
  "$ROOT/Sources/IdentityProof/LatencyTelemetry.swift"
  "$ROOT/Sources/IdentityProof/UserTakeoverPolicy.swift"
  "$ROOT/Sources/IdentityProof/ActionLoopBreaker.swift"
  "$ROOT/Sources/IdentityProof/AgentUpgradePresentation.swift"
)
for arch in arm64 x86_64; do
  xcrun swiftc -swift-version 6 -parse-as-library -O -target "$arch-apple-macos13" \
    -import-objc-header PermissionRequestBridge.h \
    main.swift L10n.swift ControlCenter.swift MenuViews.swift Onboarding.swift EscapeMonitor.swift "${PROOF[@]}" \
    -framework AppKit -framework ApplicationServices -framework CoreGraphics \
    -o "$out/agent-$arch"
done
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
lipo -create "$out/agent-arm64" "$out/agent-x86_64" -output "$app/Contents/MacOS/XYZLCUAgent"
if [[ "$IDENTITY" == "-" ]]; then
  codesign --force --deep --sign - --identifier com.xyztech.xyzlcu.agent.control "$app"
else
  codesign "${SIGN_ARGS[@]}" --force --sign "$IDENTITY" --identifier com.xyztech.xyzlcu.agent.control "$app"
fi
codesign --verify --strict --verbose=2 "$app"
lipo -archs "$app/Contents/MacOS/XYZLCUAgent"
codesign -dr - "$app"
echo "$app"
