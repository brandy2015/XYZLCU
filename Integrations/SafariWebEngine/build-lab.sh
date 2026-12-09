#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
dest="${1:?provide a new absolute output directory}"
shift
sign_args=(CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO)
if [[ $# -ne 0 ]]; then
    [[ $# -eq 2 && "$1" == "--sign-team" && "$2" =~ ^[A-Z0-9]{10}$ ]] || {
        echo "Usage: $0 /absolute/new-directory [--sign-team TEAMID]" >&2; exit 2;
    }
    # Existing local development identity only. No provisioning updates,
    # account changes, app-group registration, or automatic permission grant.
    sign_args=(CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=Apple Development" "DEVELOPMENT_TEAM=$2" PROVISIONING_PROFILE_SPECIFIER= ENABLE_HARDENED_RUNTIME=YES)
fi
[[ "$dest" = /* && ! -e "$dest" ]]
mkdir -m 700 "$dest"
xcrun safari-web-extension-packager "$PWD/Extension" --project-location "$dest" --app-name XYZLCUWebLab --bundle-identifier com.xyztech.xyzlcu.weblab --swift --macos-only --no-open --no-prompt
project="$dest/XYZLCUWebLab"
cp Native/AppDelegate.swift "$project/XYZLCUWebLab/AppDelegate.swift"
cp Native/SafariStateReadPolicy.swift "$project/XYZLCUWebLab/SafariStateReadPolicy.swift"
cp Native/SafariDeliveryPolicy.swift "$project/XYZLCUWebLab/SafariDeliveryPolicy.swift"
cp Native/SafariWebExtensionHandler.swift "$project/XYZLCUWebLab Extension/SafariWebExtensionHandler.swift"
cp Native/ViewController.swift "$project/XYZLCUWebLab/ViewController.swift"
# Shared approved brand resources; current checkpoint has only native small
# sizes. Never stretch the small PNG to manufacture the missing master slots.
brand="$PWD/../../Assets/Brand"
cp -R "$brand/AppIcon.appiconset/." "$project/XYZLCUWebLab/Assets.xcassets/AppIcon.appiconset/"
if [[ -d "$brand/LargeIcon.imageset" ]]; then
    cp -R "$brand/LargeIcon.imageset/." "$project/XYZLCUWebLab/Assets.xcassets/LargeIcon.imageset/"
fi
cp "$brand/HostIcon.png" "$project/XYZLCUWebLab/Resources/Icon.png"
python3 - "$project/XYZLCUWebLab/Resources/Base.lproj/Main.html" "$brand/HostIcon.png" <<'PYICON'
import re, struct, sys
from pathlib import Path
page, icon = map(Path, sys.argv[1:])
w,h=struct.unpack(">II",icon.read_bytes()[16:24])
if w != h: raise SystemExit("Expected square host icon")
size=min(128,w)
s=page.read_text()
pattern=r'(<img src="../Icon.png" width=")128(" height=")128(")'
s,count=re.subn(pattern,lambda m: m[1]+str(size)+m[2]+str(size)+m[3],s)
if count != 1: raise SystemExit("Generated host icon element changed")
page.write_text(s)
PYICON

# Xcode 27.2's packager generates a different host identifier despite the
# requested bundle identifier. Correct only that known generated target.
python3 - "$project" <<'PYFIX'
import sys
from pathlib import Path
root = Path(sys.argv[1])
p = root / "XYZLCUWebLab.xcodeproj/project.xcproj"
if not p.exists():
    raise SystemExit("Unsupported generated project format; inspect manually.")
s = p.read_text()
old = '"PRODUCT_BUNDLE_IDENTIFIER": "com.xyztech.xyzlcu.XYZLCUWebLab"'
new = '"PRODUCT_BUNDLE_IDENTIFIER": "com.xyztech.xyzlcu.weblab"'
ext = '"PRODUCT_BUNDLE_IDENTIFIER": "com.xyztech.xyzlcu.weblab.Extension"'
if s.count(ext) != 1:
    raise SystemExit("Unexpected extension target bundle identifier")
if s.count(old) == 1:
    s = s.replace(old, new, 1)
elif s.count(new) != 1:
    raise SystemExit("Unexpected host target bundle identifier")
entry = '{ "path": "AppDelegate.swift", "target-membership": [ "XYZLCUWebLab/compile-sources" ] },'
extra = '{ "path": "SafariStateReadPolicy.swift", "target-membership": [ "XYZLCUWebLab/compile-sources" ] },'
delivery = '{ "path": "SafariDeliveryPolicy.swift", "target-membership": [ "XYZLCUWebLab/compile-sources" ] },'
if s.count(entry) != 1 or extra in s or delivery in s:
    raise SystemExit("Unexpected generated host source membership")
s = s.replace(entry, entry + "\n        " + extra + "\n        " + delivery, 1)
p.write_text(s)
PYFIX
# Do not intentionally change extension elections or website permissions.
# Xcode itself may register the development bundle.
native_version="$(python3 lab-version.py)"
xcodebuild -project "$project/XYZLCUWebLab.xcodeproj" -scheme XYZLCUWebLab -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath "$dest/DerivedData" "${sign_args[@]}" REGISTER_APP_GROUPS=NO ENABLE_USER_SELECTED_FILES=none ENABLE_OUTGOING_NETWORK_CONNECTIONS=NO MACOSX_DEPLOYMENT_TARGET=13.0 SWIFT_VERSION=6.0 "MARKETING_VERSION=$native_version" "CURRENT_PROJECT_VERSION=$native_version" build
python3 lab-version.py --verify "$dest/DerivedData/Build/Products/Debug/XYZLCUWebLab.app"
