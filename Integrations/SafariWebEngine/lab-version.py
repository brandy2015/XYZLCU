#!/usr/bin/env python3
"""Derive and verify native development bundle versions from the lab manifest."""
import argparse
import json
from pathlib import Path
import plistlib
import re

ROOT = Path(__file__).resolve().parent
HOST = "com.xyztech.xyzlcu.weblab"
EXTENSION = HOST + ".Extension"

def native_version(manifest):
    value = manifest.get("version")
    if not isinstance(value, str) or not re.fullmatch(r"(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]?)\.(0|[1-9][0-9]?)", value):
        raise ValueError("Expected a bounded three-component numeric manifest version")
    major, minor, patch = map(int, value.split("."))
    if major >= 9999:
        raise ValueError("Native major component would overflow")
    # Native template builds used 1.0 / build 1. Offset major by one
    # to preserve the old native numbering floor without relabeling the
    # experimental browser manifest as a production 1.x release.
    return f"{major + 1}.{minor}.{patch}"

def verify(app, manifest, version):
    extension = app / "Contents/PlugIns/XYZLCUWebLab Extension.appex"
    for bundle, identifier in ((app, HOST), (extension, EXTENSION)):
        info = plistlib.loads((bundle / "Contents/Info.plist").read_bytes())
        if (info.get("CFBundleIdentifier"), info.get("CFBundleShortVersionString"),
            info.get("CFBundleVersion")) != (identifier, version, version):
            raise RuntimeError(f"Native version or identifier mismatch: {bundle.name}")
    packaged = json.loads((extension / "Contents/Resources/manifest.json").read_text())
    if packaged != manifest:
        raise RuntimeError("Packaged manifest differs from source")
    print(f"VERSION_VERIFIED manifest={manifest['version']} native={version}")

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify", type=Path)
    args = parser.parse_args()
    manifest = json.loads((ROOT / "Extension/manifest.json").read_text())
    version = native_version(manifest)
    if args.verify:
        verify(args.verify, manifest, version)
    else:
        print(version)

if __name__ == "__main__":
    main()
