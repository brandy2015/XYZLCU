#!/bin/bash
# Produce one portable, ad-hoc signed XYZLCU.app with its own task helper.
# Only a ZIP leaves the private stage. No install, registration or service.
# Usage: scripts/build_xyzlcu.sh [/absolute/new/output [/absolute/trusted/xyzlcu-core]]
set -euo pipefail
umask 077
cd "$(dirname "$0")/.."
version=$(sed -n 's/^let version = "\(.*\)"$/\1/p' Sources/xyzlcu/main.swift)
dest="${1:-$PWD/build/XYZLCU-$version}"
core="${2-$PWD/build/xyzlcu-core}"
if [[ $# -gt 2 || "$dest" != /* || -e "$dest" || -L "$dest" || "$core" != /* ]]; then
    echo "Provide a new absolute output directory and optionally an absolute path to a trusted local core." >&2
    exit 2
fi
if [[ ! -f "$core" || ! -x "$core" ]]; then
    echo "Build the project pair first with XYZLCU_SIGN_IDENTITY=- ./build.sh" >&2
    exit 2
fi
client=$(sed -n 's/^#define VERSION "\(.*\)"$/\1/p' Sources/client/xyzlcu.c)
check_agent_version() {
    local agent short
    if [[ "$(plutil -extract CFBundleIdentifier raw "$1")" != "com.xyztech.xyzlcu.agent.control" ||
          "$(plutil -extract CFBundleName raw "$1")" != "XYZLCU" ||
          "$(plutil -extract CFBundleDisplayName raw "$1")" != "XYZLCU" ||
          "$(plutil -extract CFBundleExecutable raw "$1")" != "XYZLCUAgent" ]]; then
        echo "Refusing an unexpected application identity." >&2
        exit 1
    fi
    agent=$(plutil -extract XYZLCUDevelopmentVersion raw "$1")
    short=$(plutil -extract CFBundleShortVersionString raw "$1")
    if [[ -z "$version" || "$client" != "$version" || "$agent" != "$version" || "$short" != "${version%%-*}" ]]; then
        echo "Agent, CLI and core development versions must match." >&2
        exit 1
    fi
}
check_agent_version Integrations/AgentControlCenter/Info.plist

# build/xyzlcu-core can be switched to a different pair. Resolve it only for
# this copy, then verify, probe and embed the same private file.
stage=$(mktemp -d "${TMPDIR:-/tmp}/xyzlcu-app.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
snapshot="$stage/xyzlcu-core"
cp -L "$core" "$snapshot"
for arch in arm64 x86_64; do lipo "$snapshot" -verify_arch "$arch"; done
codesign --verify --strict --all-architectures "$snapshot"

# Even --version records latency. Keep all probe state inside the stage.
printf 'xyzlcu %s\n' "$version" > "$stage/expected-version"
env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin HOME="$stage" CFFIXED_USER_HOME="$stage" TMPDIR="$stage" \
    XYZLCU_DAEMON=0 XYZLCU_AUTOSTART=0 XYZLCU_SOCKET="$stage/unused.sock" \
    "$snapshot" --version </dev/null | cmp -s "$stage/expected-version" - || {
    echo "Build the matching development core first." >&2
    exit 1
}
XYZLCU_SIGN_IDENTITY="" XYZLCU_AGENT_SIGN_IDENTITY="" XYZLCU_AGENT_STABLE=0 XYZLCU_AGENT_ADHOC=1 \
    bash Integrations/AgentControlCenter/build.sh "$stage/agent" "$snapshot"
sourceApp="$stage/agent/XYZLCU.app"
metadata="$sourceApp/Contents/Info.plist"
check_agent_version "$metadata"
archive="XYZLCU-$version.zip"
ditto -c -k --norsrc --keepParent "$sourceApp" "$stage/$archive"
ditto -x -k "$stage/$archive" "$stage/check.noindex"
restored="$stage/check.noindex/XYZLCU.app"
check_agent_version "$restored/Contents/Info.plist"
diff -qr "$sourceApp" "$restored"
codesign --verify --deep --strict --all-architectures "$restored"
for arch in arm64 x86_64; do lipo "$restored/Contents/MacOS/XYZLCUAgent" -verify_arch "$arch"; done
mkdir -m 700 "$dest"
cp "$stage/$archive" "$dest/$archive"
cmp "$stage/$archive" "$dest/$archive"
echo "$dest/$archive"
