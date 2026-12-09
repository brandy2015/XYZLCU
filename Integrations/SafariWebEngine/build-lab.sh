#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
dest="${1:?provide a new absolute output directory}"
shift
sign_args=(CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO)
receipt_mirror=NO
team=""
if [[ $# -ne 0 ]]; then
    [[ ( $# -eq 2 || $# -eq 3 ) && "$1" == "--sign-team" && "$2" =~ ^[A-Z0-9]{10}$ ]] || {
        echo "Usage: $0 /absolute/new-directory [--sign-team TEAMID [--receipt-mirror]]" >&2; exit 2;
    }
    team="$2"
    if [[ $# -eq 3 ]]; then
        [[ "$3" == "--receipt-mirror" ]] || { echo "Unknown explicit opt-in" >&2; exit 2; }
        receipt_mirror=YES
    fi
    # Existing local development identity only. No provisioning updates,
    # account changes, app-group registration, or automatic permission grant.
    sign_args=(CODE_SIGNING_ALLOWED=YES CODE_SIGNING_REQUIRED=YES CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=Apple Development" "DEVELOPMENT_TEAM=$team" PROVISIONING_PROFILE_SPECIFIER= ENABLE_HARDENED_RUNTIME=YES)
fi
[[ "$dest" = /* && ! -e "$dest" ]]
mkdir -m 700 "$dest"
xcrun safari-web-extension-packager "$PWD/Extension" --project-location "$dest" --app-name XYZLCUWebLab --bundle-identifier com.xyztech.xyzlcu.weblab --swift --macos-only --no-open --no-prompt
project="$dest/XYZLCUWebLab"
cp Native/AppDelegate.swift "$project/XYZLCUWebLab/AppDelegate.swift"
cp Native/SafariStateReadPolicy.swift "$project/XYZLCUWebLab/SafariStateReadPolicy.swift"
cp Native/SafariDeliveryPolicy.swift "$project/XYZLCUWebLab/SafariDeliveryPolicy.swift"
cp Native/LabNativeRequest.swift "$project/XYZLCUWebLab/LabNativeRequest.swift"
cp Native/LabReceiptMirror.swift "$project/XYZLCUWebLab/LabReceiptMirror.swift"
cp Native/LabReceiptMirror.swift "$project/XYZLCUWebLab Extension/LabReceiptMirror.swift"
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
# Versioned host interface replaces only generated local HTML resources.
cp Native/Resources/Main.html "$project/XYZLCUWebLab/Resources/Base.lproj/Main.html"
cp Native/Resources/Style.css "$project/XYZLCUWebLab/Resources/Style.css"
cp Native/Resources/Script.js "$project/XYZLCUWebLab/Resources/Script.js"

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
contract = '{ "path": "LabNativeRequest.swift", "target-membership": [ "XYZLCUWebLab/compile-sources" ] },'
if contract in s:
    raise SystemExit("Unexpected generated contract source membership")
host_mirror = '{ "path": "LabReceiptMirror.swift", "target-membership": [ "XYZLCUWebLab/compile-sources" ] },'
extension_entry = '{ "path": "SafariWebExtensionHandler.swift", "target-membership": [ "XYZLCUWebLab Extension/compile-sources" ] },'
extension_mirror = '{ "path": "LabReceiptMirror.swift", "target-membership": [ "XYZLCUWebLab Extension/compile-sources" ] },'
if s.count(extension_entry) != 1 or host_mirror in s or extension_mirror in s:
    raise SystemExit("Unexpected generated mirror source membership")
s = s.replace(entry, entry + "\n        " + extra + "\n        " + delivery + "\n        " + contract + "\n        " + host_mirror, 1)
s = s.replace(extension_entry, extension_entry + "\n        " + extension_mirror, 1)
p.write_text(s)
PYFIX
if [[ "$receipt_mirror" == YES ]]; then
    # Explicit optional capability, not enabled by default. Only configure a
    # dedicated team-prefixed group in the new generated project.
    python3 configure-receipt-mirror.py "$project" --team "$team"
fi
# Do not intentionally change extension elections or website permissions.
# Xcode itself may register the development bundle.
native_version="$(python3 lab-version.py)"
xcodebuild -project "$project/XYZLCUWebLab.xcodeproj" -scheme XYZLCUWebLab -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath "$dest/DerivedData" "${sign_args[@]}" REGISTER_APP_GROUPS=NO ENABLE_USER_SELECTED_FILES=none ENABLE_OUTGOING_NETWORK_CONNECTIONS=NO MACOSX_DEPLOYMENT_TARGET=13.0 SWIFT_VERSION=6.0 "MARKETING_VERSION=$native_version" "CURRENT_PROJECT_VERSION=$native_version" build
python3 lab-version.py --verify "$dest/DerivedData/Build/Products/Debug/XYZLCUWebLab.app"
