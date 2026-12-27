#!/bin/bash
# Build the complete universal GitHub Release archive:
#   xyzlcu, xyzlcu-core, one self-contained XYZLCU.app, install.sh, install_pair.py,
#   LICENSE, RELEASE_NOTES.md, BUILD_MANIFEST.json
# Usage: ./scripts/package_release.sh [output-directory]   (default: build/release)
# Signing: xyzlcu, xyzlcu-core and XYZLCU.app are signed with a valid
# "Developer ID Application" certificate when the keychain has one (hardened
# runtime + secure timestamp). Set XYZLCU_SIGN_IDENTITY to pick an identity, or
# XYZLCU_RELEASE_ADHOC=1 (or XYZLCU_ADHOC=1 / XYZLCU_AGENT_ADHOC=1) to build an
# ad-hoc signed contributor archive. Without a Developer ID certificate the
# package falls back to ad-hoc. Run from a clean checkout of the release commit.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
OUT="${1:-$ROOT/build/release}"
VERSION="$(sed -n 's/^let version = "\(.*\)"$/\1/p' Sources/xyzlcu/main.swift)"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ ]] || { echo "cannot read version" >&2; exit 1; }
COMMIT="$(git rev-parse HEAD)"
if [[ -n "$(git status --porcelain)" ]]; then
  echo "warning: working tree is not clean; packaged source files are compared with HEAD by the verifier" >&2
fi
STEM="xyzlcu-v$VERSION-macos-universal"

if [[ "${XYZLCU_RELEASE_ADHOC:-}" == "1" ]]; then
  XYZLCU_ADHOC=1 ./build.sh
else
  ./build.sh
fi
APP_STAGE="$(mktemp -d "${TMPDIR:-/tmp}/xyzlcu-release-app-XXXXXX")"
rm -rf "$APP_STAGE"
trap 'rm -rf "$APP_STAGE"' EXIT
if [[ "${XYZLCU_RELEASE_ADHOC:-}" == "1" || "${XYZLCU_ADHOC:-}" == "1" || "${XYZLCU_AGENT_ADHOC:-}" == "1" ]]; then
  (cd Integrations/AgentControlCenter && XYZLCU_AGENT_ADHOC=1 ./build.sh "$APP_STAGE" "$ROOT/build/xyzlcu-core")
else
  (cd Integrations/AgentControlCenter && ./build.sh "$APP_STAGE" "$ROOT/build/xyzlcu-core")
fi

mkdir -p "$OUT"
STAGE="$OUT/$STEM"
rm -rf "$STAGE" "$OUT/$STEM.zip" "$OUT/SHA256SUMS"
mkdir -p "$STAGE"
cp build/xyzlcu build/xyzlcu-core "$STAGE/"
ditto "$APP_STAGE/XYZLCU.app" "$STAGE/XYZLCU.app"
cmp "$STAGE/xyzlcu-core" "$STAGE/XYZLCU.app/Contents/Helpers/xyzlcu-core"
cp scripts/install_pair.py LICENSE "$STAGE/"
cp install.sh "$STAGE/install.sh"
chmod 755 "$STAGE/install.sh" "$STAGE/xyzlcu" "$STAGE/xyzlcu-core"

# Release notes: reuse a committed release body when present, otherwise summarize.
if [[ -f "$ROOT/docs/release-notes/v$VERSION.md" ]]; then
  cp "$ROOT/docs/release-notes/v$VERSION.md" "$STAGE/RELEASE_NOTES.md"
else
  cat > "$STAGE/RELEASE_NOTES.md" <<EOF
# XYZLCU $VERSION

Complete universal macOS package: \`xyzlcu\`, \`xyzlcu-core\`, and the menu-bar app \`XYZLCU.app\`.

## Install / 安装

\`\`\`sh
shasum -a 256 -c SHA256SUMS
unzip $STEM.zip
cd $STEM
./install.sh
xyzlcu --version
\`\`\`

\`./install.sh\` installs \`~/.local/bin/xyzlcu\` + \`xyzlcu-core\` and \`/Applications/XYZLCU.app\`.
See CHANGELOG.md for details. Official releases sign \`xyzlcu\`, \`xyzlcu-core\` and
\`XYZLCU.app\` with Developer ID Application (Team 9GZYHL8TWB) and the hardened
runtime, so macOS Accessibility and Screen Recording grants stay stable across
upgrades. The package is not notarized; if Gatekeeper quarantines a downloaded
copy, clear it with \`xattr -dr com.apple.quarantine .\` before \`./install.sh\`
(\`install.sh\` also clears it on the installed app).
EOF
fi
printf '\nSource commit: %s\n' "$COMMIT" >> "$STAGE/RELEASE_NOTES.md"

python3 - "$STAGE" "$VERSION" "$COMMIT" <<'PY'
import hashlib, json, sys
from pathlib import Path
stage, version, commit = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
files = ["xyzlcu", "xyzlcu-core", "install_pair.py", "install.sh", "LICENSE", "RELEASE_NOTES.md"]
sha = {name: hashlib.sha256((stage / name).read_bytes()).hexdigest() for name in files}
app = {}
for path in sorted((stage / "XYZLCU.app").rglob("*")):
    if path.is_file():
        app[path.relative_to(stage).as_posix()] = hashlib.sha256(path.read_bytes()).hexdigest()
manifest = {"schema": 2, "version": version, "source_commit": commit, "sha256": sha, "app_sha256": app}
(stage / "BUILD_MANIFEST.json").write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
PY

# zip -qry keeps Unix permissions and stores no __MACOSX AppleDouble entries
# (ditto --sequesterRsrc adds them here because of com.apple.provenance xattrs).
xattr -cr "$STAGE" 2>/dev/null || true
(cd "$OUT" && zip -qry "$STEM.zip" "$STEM")
(cd "$OUT" && shasum -a 256 "$STEM.zip" > SHA256SUMS)
rm -rf "$STAGE"
echo "$OUT/$STEM.zip"
cat "$OUT/SHA256SUMS"
