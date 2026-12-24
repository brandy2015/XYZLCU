#!/bin/bash
# Build the complete universal GitHub Release archive:
#   xyzlcu, xyzlcu-core, XYZLCU.app (menu-bar app), install.sh, install_pair.py,
#   LICENSE, RELEASE_NOTES.md, BUILD_MANIFEST.json
# Usage: ./scripts/package_release.sh [output-directory]   (default: build/release)
# The CLI/Core and XYZLCU.app in the archive are ad-hoc signed so the package
# verifies on any Mac. Run from a clean checkout of the release commit.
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

./build.sh
APP_STAGE="$(mktemp -d "${TMPDIR:-/tmp}/xyzlcu-release-app-XXXXXX")"
rm -rf "$APP_STAGE"
trap 'rm -rf "$APP_STAGE"' EXIT
(cd Integrations/AgentControlCenter && XYZLCU_AGENT_ADHOC=1 ./build.sh "$APP_STAGE")

mkdir -p "$OUT"
STAGE="$OUT/$STEM"
rm -rf "$STAGE" "$OUT/$STEM.zip" "$OUT/SHA256SUMS"
mkdir -p "$STAGE"
cp build/xyzlcu build/xyzlcu-core "$STAGE/"
ditto "$APP_STAGE/XYZLCU.app" "$STAGE/XYZLCU.app"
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
See CHANGELOG.md for details. The binaries and app are ad-hoc signed, not notarized.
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
