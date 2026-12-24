#!/bin/bash
# Compile and run the Foundation-only 0.15.3-dev.1 breakthrough policies on Linux.
set -euo pipefail
cd "$(dirname "$0")/.."
SWIFT="${SWIFT:-swift}"
if ! command -v "$SWIFT" >/dev/null 2>&1; then
  if [[ -x /opt/swift/usr/bin/swift ]]; then SWIFT=/opt/swift/usr/bin/swift
  elif [[ -x /tmp/swift-install/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin/swift ]]; then
    SWIFT=/tmp/swift-install/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin/swift
  else echo "swift toolchain not found" >&2; exit 2
  fi
fi
SWIFTC="${SWIFT}c"
if [[ "$SWIFT" == */swift ]]; then SWIFTC="${SWIFT}c"; fi
OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
"$SWIFTC" -parse-as-library \
  Sources/IdentityProof/BackgroundControlPolicy.swift \
  Sources/IdentityProof/VisionOCRPolicy.swift \
  Sources/IdentityProof/BrowserDOMPolicy.swift \
  Sources/IdentityProof/MobileControlPolicy.swift \
  Sources/IdentityProof/GuideSessionPolicy.swift \
  Sources/IdentityProof/GuideModeState.swift \
  Sources/IdentityProof/AgentUpgradePresentation.swift \
  Sources/IdentityProof/AgentControlMenuPresentation.swift \
  Sources/IdentityProof/AgentControlCenterState.swift \
  Sources/IdentityProof/SpeedProfile.swift \
  Sources/IdentityProof/LatencyTelemetry.swift \
  Sources/IdentityProof/ActionLoopBreaker.swift \
  Sources/IdentityProof/UserTakeoverPolicy.swift \
  Sources/IdentityProof/CLIOptionValuePolicy.swift \
  scripts/linux_breakthrough_policy_test.swift \
  -o "$OUT/breakthrough-policy-test"
"$OUT/breakthrough-policy-test"
