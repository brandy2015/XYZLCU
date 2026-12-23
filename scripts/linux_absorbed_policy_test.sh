#!/bin/bash
# Compile and run the Foundation-only absorbed-upgrade policies on Linux.
set -euo pipefail
cd "$(dirname "$0")/.."
SWIFT="${SWIFT:-swift}"
if ! command -v "$SWIFT" >/dev/null 2>&1; then
  if [[ -x /opt/swift/usr/bin/swift ]]; then SWIFT=/opt/swift/usr/bin/swift
  else echo "swift toolchain not found" >&2; exit 2
  fi
fi
OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
"$SWIFT"c -parse-as-library \
  Sources/IdentityProof/OverlayCapturePolicy.swift \
  Sources/IdentityProof/UserTakeoverPolicy.swift \
  Sources/IdentityProof/ActionLoopBreaker.swift \
  Sources/IdentityProof/LatencyTelemetry.swift \
  Sources/IdentityProof/PrivateCapturePolicy.swift \
  Sources/IdentityProof/SessionScopePolicy.swift \
  Sources/IdentityProof/HybridRoutePolicy.swift \
  Sources/IdentityProof/GuideSessionPolicy.swift \
  Sources/IdentityProof/EmergencyStopPolicy.swift \
  scripts/linux_absorbed_policy_test.swift \
  -o "$OUT/absorbed-policy-test"
"$OUT/absorbed-policy-test"
