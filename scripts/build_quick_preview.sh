#!/bin/bash
# Assemble a separate ad-hoc preview using the project's already-built core.
# Never install, start a service, use a signing identity or edit the stable app.
# Usage: scripts/build_quick_preview.sh [/absolute/new/output [/absolute/trusted/xyzlcu-core]]
set -euo pipefail
cd "$(dirname "$0")/.."
dest="${1:-$PWD/build/CodexTasks-2.0.0-rc.1}"
core="${2-$PWD/build/xyzlcu-core}"
if [[ $# -gt 2 || "$dest" != /* || -e "$dest" || -L "$dest" || "$core" != /* ]]; then
    echo "Provide a new absolute output directory and optionally an absolute path to a trusted local core." >&2
    exit 2
fi
if [[ ! -f "$core" || ! -x "$core" ]]; then
    echo "Build the project pair first with XYZLCU_SIGN_IDENTITY=- ./build.sh" >&2
    exit 2
fi
version=$(sed -n 's/^let version = "\(.*\)"$/\1/p' Sources/xyzlcu/main.swift)
client=$(sed -n 's/^#define VERSION "\(.*\)"$/\1/p' Sources/client/xyzlcu.c)
check_agent_version() {
    local agent short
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
stage=$(mktemp -d "${TMPDIR:-/tmp}/xyzlcu-quick.XXXXXXXX")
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
    bash Integrations/AgentControlCenter/build.sh "$stage/agent"
sourceApp="$stage/agent/XYZLCU.app"
metadata="$sourceApp/Contents/Info.plist"
check_agent_version "$metadata"
identifier="com.xyztech.xyzlcu.quick.codex"
plutil -replace CFBundleIdentifier -string "$identifier" "$metadata"
plutil -replace CFBundleName -string "XYZLCU Quick" "$metadata"
plutil -replace CFBundleDisplayName -string "XYZLCU Quick" "$metadata"
mkdir -p "$sourceApp/Contents/Helpers"
mv "$snapshot" "$sourceApp/Contents/Helpers/xyzlcu-core"
codesign --force --sign - --identifier "$identifier" "$sourceApp"
codesign --verify --deep --strict "$sourceApp"
mkdir -m 700 "$dest"
ditto "$sourceApp" "$dest/XYZLCU Quick.app"
codesign --verify --deep --strict "$dest/XYZLCU Quick.app"
echo "$dest/XYZLCU Quick.app"
