#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ $# -ne 1 || "$1" != /* ]]; then
  echo "usage: XYZLCU_PROBE_SIGN_IDENTITY=<development identity> ./build.sh /absolute/new/output-directory" >&2
  exit 2
fi
: "${XYZLCU_PROBE_SIGN_IDENTITY:?Select an existing development signing identity explicitly}"
if [[ "$XYZLCU_PROBE_SIGN_IDENTITY" == "-" || -e "$1" ]]; then
  echo "Refusing ad-hoc signing or existing output." >&2
  exit 2
fi
out="$1"
mkdir -m 700 "$out"
app="$out/XYZLCU Agent Identity Probe.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
for arch in arm64 x86_64; do
  xcrun swiftc -swift-version 6 -parse-as-library -O -target "$arch-apple-macos13" -import-objc-header PermissionRequestBridge.h main.swift PermissionGuide.swift -o "$out/probe-$arch"
done
lipo -create "$out/probe-arm64" "$out/probe-x86_64" -output "$app/Contents/MacOS/XYZLCUAgentProbe"
codesign --force --sign "$XYZLCU_PROBE_SIGN_IDENTITY" --identifier com.xyztech.xyzlcu.agent.probe "$app"
codesign --verify --strict --verbose=2 "$app"
lipo -archs "$app/Contents/MacOS/XYZLCUAgentProbe"
codesign -dr - "$app"
echo "$app"
