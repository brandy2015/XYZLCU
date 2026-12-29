#!/bin/bash
# Build the XYZLCU app. Packaging passes a trusted, already signed task core
# as the second argument so a user can move the app on its own.
# Usage:
#   ./build.sh /absolute/new/output
#       Auto: a valid "Developer ID Application" certificate if the keychain has
#       one (hardened runtime + secure timestamp); otherwise the stable local
#       identity when it already exists; otherwise ad-hoc.
#   XYZLCU_AGENT_SIGN_IDENTITY='<identity or SHA-1>' ./build.sh /absolute/new/output
#   XYZLCU_AGENT_STABLE=1 ./build.sh /absolute/new/output
#   XYZLCU_AGENT_ADHOC=1 ./build.sh /absolute/new/output
# XYZLCU_AGENT_ADHOC=1 forces ad-hoc signing (portable contributor archives);
# XYZLCU_AGENT_STABLE=1 keeps the stable local identity so privacy grants persist.
set -euo pipefail
cd "$(dirname "$0")"
if [[ $# -lt 1 || $# -gt 2 || "$1" != /* ]]; then
  echo "usage: ./build.sh /absolute/new/output-directory [/absolute/trusted/xyzlcu-core]" >&2
  exit 2
fi
if [[ -e "$1" || -L "$1" ]]; then
  echo "Refusing existing output." >&2
  exit 2
fi
if [[ $# -eq 2 && ( "$2" != /* || ! -f "$2" || ! -x "$2" ) ]]; then
  echo "Expected a trusted executable task core at an absolute path." >&2
  exit 2
fi
ROOT="$(cd ../.. && pwd)"
IDENTITY="${XYZLCU_AGENT_SIGN_IDENTITY:-${XYZLCU_SIGN_IDENTITY:-}}"
SIGN_ARGS=()
SIGN_MODE=""
LOCAL_KC="$HOME/Library/Keychains/xyzlcu-signing.keychain-db"
if [[ "${XYZLCU_AGENT_ADHOC:-}" == "1" ]]; then
  if [[ "${XYZLCU_AGENT_STABLE:-}" == "1" || -n "$IDENTITY" ]]; then
    echo "XYZLCU_AGENT_ADHOC=1 cannot be combined with a stable or explicit identity." >&2
    exit 2
  fi
  IDENTITY="-"
  SIGN_MODE="adhoc"
elif [[ "${XYZLCU_AGENT_STABLE:-}" == "1" ]]; then
  IDENTITY="$("$ROOT/scripts/local-identity.sh")"
  SIGN_ARGS=(--keychain "$LOCAL_KC")
  SIGN_MODE="local"
elif [[ -n "$IDENTITY" ]]; then
  if [[ "$IDENTITY" == "-" ]]; then
    echo "Refusing ad-hoc signing for XYZLCU.app unless XYZLCU_AGENT_ADHOC=1 is set." >&2
    exit 2
  fi
  KIND="$("$ROOT/scripts/signing-identity.sh" "$IDENTITY" | sed -n 2p)"
  if [[ "$KIND" == "developer-id" ]]; then SIGN_MODE="developer-id"; else SIGN_MODE="other"; fi
elif [[ "$("$ROOT/scripts/signing-identity.sh" | sed -n 2p)" == "developer-id" ]]; then
  IDENTITY="$("$ROOT/scripts/signing-identity.sh" | sed -n 1p)"
  SIGN_MODE="developer-id"
elif [[ -f "$LOCAL_KC" ]]; then
  IDENTITY="$("$ROOT/scripts/local-identity.sh")"
  SIGN_ARGS=(--keychain "$LOCAL_KC")
  SIGN_MODE="local"
else
  echo "No Developer ID or stable local identity found; signing XYZLCU.app ad-hoc." >&2
  IDENTITY="-"
  SIGN_MODE="adhoc"
fi
out="$1"
mkdir -m 700 "$out"
app="$out/XYZLCU.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
if [[ $# -eq 2 ]]; then
  helper="$app/Contents/Helpers/xyzlcu-core"
  mkdir "$app/Contents/Helpers"
  cp -L "$2" "$helper"
  for arch in arm64 x86_64; do lipo "$helper" -verify_arch "$arch"; done
  codesign --verify --strict --all-architectures "$helper"
  codesign -d --verbose=2 "$helper" 2>&1 | grep -Fx 'Identifier=com.xyztech.xyzlcu' >/dev/null
fi
for lproj in Resources/*.lproj; do
  cp -R "$lproj" "$app/Contents/Resources/"
  plutil -lint "$app/Contents/Resources/$(basename "$lproj")/Localizable.strings"
done
PROOF=(
  "$ROOT/Sources/IdentityProof/StrictJSON.swift"
  "$ROOT/Sources/IdentityProof/QuickActionPolicy.swift"
  "$ROOT/Sources/IdentityProof/QuickCodexEvents.swift"
  "$ROOT/Sources/IdentityProof/QuickCodexPlan.swift"
  "$ROOT/Sources/IdentityProof/QuickCodexDraft.swift"
  "$ROOT/Sources/IdentityProof/QuickTextSource.swift"
  "$ROOT/Sources/IdentityProof/CommandDeadline.swift"
  "$ROOT/Sources/IdentityProof/OCRRecognitionBudget.swift"
  "$ROOT/Sources/IdentityProof/VisionOCRPolicy.swift"
  "$ROOT/Sources/IdentityProof/VisionTextRecognition.swift"
  "$ROOT/Sources/IdentityProof/QuickImageSource.swift"
  "$ROOT/Sources/IdentityProof/CompactElementContract.swift"
  "$ROOT/Sources/IdentityProof/ActionPreviewPolicy.swift"
  "$ROOT/Sources/IdentityProof/EmergencyStopPolicy.swift"
  "$ROOT/Sources/IdentityProof/SpeedProfile.swift"
  "$ROOT/Sources/IdentityProof/AgentControlCenterState.swift"
  "$ROOT/Sources/IdentityProof/AgentControlStorage.swift"
  "$ROOT/Sources/IdentityProof/AgentControlMenuPresentation.swift"
  "$ROOT/Sources/IdentityProof/AgentReadiness.swift"
  "$ROOT/Sources/IdentityProof/GuideSessionPolicy.swift"
  "$ROOT/Sources/IdentityProof/GuideModeState.swift"
  "$ROOT/Sources/IdentityProof/SessionScopePolicy.swift"
  "$ROOT/Sources/IdentityProof/LatencyTelemetry.swift"
  "$ROOT/Sources/IdentityProof/UserTakeoverPolicy.swift"
  "$ROOT/Sources/IdentityProof/ActionLoopBreaker.swift"
  "$ROOT/Sources/IdentityProof/AgentUpgradePresentation.swift"
  "$ROOT/Sources/IdentityProof/UpdatePolicy.swift"
  "$ROOT/Sources/IdentityProof/UpgradeDiagnostics.swift"
  "$ROOT/Sources/IdentityProof/CacheCleanupPolicy.swift"
)
for arch in arm64 x86_64; do
  xcrun swiftc -swift-version 6 -parse-as-library -O -target "$arch-apple-macos13" \
    -import-objc-header PermissionRequestBridge.h \
    main.swift L10n.swift UpdateMonitor.swift UpgradeRunner.swift LoginItemController.swift ControlCenter.swift MenuViews.swift Onboarding.swift CodexRegistration.swift EscapeMonitor.swift QuickAction*.swift "${PROOF[@]}" \
    -framework AppKit -framework ApplicationServices -framework CoreGraphics -framework Security -framework ServiceManagement \
    -o "$out/agent-$arch"
done
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
lipo -create "$out/agent-arm64" "$out/agent-x86_64" -output "$app/Contents/MacOS/XYZLCUAgent"
# Sign only the outer bundle. Re-signing nested code could change the copy
# of the core after it has been verified.
case "$SIGN_MODE" in
  adhoc)
    codesign --force --sign - --identifier com.xyztech.xyzlcu.agent.control "$app" ;;
  developer-id)
    codesign --force --options runtime --timestamp --sign "$IDENTITY" \
      --identifier com.xyztech.xyzlcu.agent.control "$app" ;;
  *)
    # bash 3.2 + set -u: expand an empty array without an "unbound variable" error.
    codesign ${SIGN_ARGS[@]+"${SIGN_ARGS[@]}"} --force --sign "$IDENTITY" \
      --identifier com.xyztech.xyzlcu.agent.control "$app" ;;
esac
echo "Signed XYZLCU.app ($SIGN_MODE)."
codesign --verify --deep --strict --all-architectures --verbose=2 "$app"
if [[ $# -eq 2 ]]; then cmp "$2" "$helper"; fi
lipo -archs "$app/Contents/MacOS/XYZLCUAgent"
codesign -dr - "$app"
echo "$app"
