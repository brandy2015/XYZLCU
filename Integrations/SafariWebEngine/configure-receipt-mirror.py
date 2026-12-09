#!/usr/bin/env python3
"""Prepare only a newly generated Lab project for explicit signed mirror testing.

No account calls, provisioning changes, app-group registration, installation,
permission grants or access to any live container.
"""
import argparse
import plistlib
import re
from pathlib import Path

KEY = "XYZLCUReceiptMirrorGroup"
TARGETS = {
    "XYZLCUWebLab": "com.xyztech.xyzlcu.weblab",
    "XYZLCUWebLab Extension": "com.xyztech.xyzlcu.weblab.Extension",
}


def configure(root, team):
    if not re.fullmatch(r"[A-Z0-9]{10}", team):
        raise ValueError("Invalid development team identifier")
    group = team + ".com.xyztech.xyzlcu.weblab.receipts"
    project = root / "XYZLCUWebLab.xcodeproj/project.xcproj"
    source = project.read_text()
    changes = []
    if '"CODE_SIGN_ENTITLEMENTS"' in source:
        raise ValueError("Generated project already has custom entitlements; inspect manually")
    for name, identity in TARGETS.items():
        target = root / name
        info = target / "Info.plist"
        entitlements = target / "ReceiptMirror.entitlements"
        if not target.is_dir() or not info.is_file() or entitlements.exists():
            raise ValueError("Unexpected generated target or existing configuration")
        marker = '"PRODUCT_BUNDLE_IDENTIFIER": "' + identity + '"'
        anchor = '"INFOPLIST_FILE": "' + name + '/Info.plist",'
        if source.count(marker) != 1 or source.count(anchor) != 1:
            raise ValueError("Unexpected generated bundle identifier or Info.plist path")
        values = plistlib.loads(info.read_bytes())
        if KEY in values:
            raise ValueError("Mirror is already configured; do not overwrite")
        values[KEY] = group
        ent = {"com.apple.security.app-sandbox": True,
               "com.apple.security.application-groups": [group]}
        changes.append((info, plistlib.dumps(values)))
        changes.append((entitlements, plistlib.dumps(ent)))
        source = source.replace(anchor, anchor + '\n        "CODE_SIGN_ENTITLEMENTS": "' +
                                name + '/ReceiptMirror.entitlements",', 1)
    # All inputs must pass before making changes to the disposable generated project.
    for path, data in changes:
        path.write_bytes(data)
    project.write_text(source)
    print("RECEIPT_MIRROR_CONFIGURATION_PREPARED", group)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("generated_project", type=Path)
    parser.add_argument("--team", required=True)
    args = parser.parse_args()
    configure(args.generated_project.resolve(strict=True), args.team)


if __name__ == "__main__":
    main()
