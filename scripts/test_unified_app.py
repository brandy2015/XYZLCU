#!/usr/bin/env python3
"""Check a local app-only ZIP against the checkout without executing it."""
import argparse
from pathlib import Path, PurePosixPath
import plistlib
import re
import stat
import zipfile

from verify_release_archive import APP, APP_FILES, APP_HELPER, APP_ID, LIMIT, ROOT, _UniquePlist, checked_bundle_info


def checked_local_bundle_info(data, version):
    """Accept exact development metadata only in this local checkout test."""
    match = re.fullmatch(r"([0-9]+\.[0-9]+\.[0-9]+)-dev\.[1-9][0-9]*", version)
    if not match:
        return checked_bundle_info(data, version)
    info = plistlib.loads(data, dict_type=_UniquePlist)
    if (not isinstance(info, dict) or info.get("CFBundleShortVersionString") != match[1]
            or info.get("XYZLCUDevelopmentVersion") != version
            or not isinstance(info.get("CFBundleVersion"), str)
            or not re.fullmatch(r"[1-9][0-9]*", info["CFBundleVersion"])):
        raise ValueError("Mismatched local development bundle metadata")
    return info


def check_app(path, core):
    ui = ROOT / "Integrations" / "AgentControlCenter"
    plist = (ui / "Info.plist").read_bytes()
    version = plistlib.loads(plist)["XYZLCUDevelopmentVersion"]
    if path.name != f"XYZLCU-{version}.zip" or path.stat().st_size > LIMIT:
        raise ValueError("Expected this checkout's app-only archive")
    helper = APP_HELPER
    agent = f"{APP}/Contents/MacOS/XYZLCUAgent"
    expected = set(APP_FILES) | {helper}
    directories = {str(parent) + "/" for name in expected
                   for parent in PurePosixPath(name).parents if parent.parts}
    with zipfile.ZipFile(path) as archive:
        entries = archive.infolist()
        if (len(entries) != len(set(archive.namelist()))
                or sum(item.file_size for item in entries) > LIMIT
                or {item.filename for item in entries if not item.is_dir()} != expected):
            raise ValueError("Expected exactly one XYZLCU.app and its task helper")
        for item in entries:
            name = item.filename
            mode = item.external_attr >> 16
            if item.is_dir():
                if name not in directories or not stat.S_ISDIR(mode):
                    raise ValueError("Unexpected archive directory")
                continue
            if (item.flag_bits & 1 or not stat.S_ISREG(mode)
                    or bool(mode & 0o111) != (name in (agent, helper))):
                raise ValueError("Invalid app file type or executable mode")
        if archive.testzip() is not None:
            raise ValueError("Unreadable application archive")
        raw = archive.read(f"{APP}/Contents/Info.plist")
        info = checked_local_bundle_info(raw, version)
        if (info["CFBundleIdentifier"] != APP_ID or info["CFBundleName"] != "XYZLCU"
                or info["CFBundleDisplayName"] != "XYZLCU" or info["CFBundleExecutable"] != "XYZLCUAgent"
                or raw != plist):
            raise ValueError("Unexpected app identity or build metadata")
        if archive.read(helper) != core.read_bytes():
            raise ValueError("The task helper differs from the selected build")
        for name in expected:
            if name.startswith(f"{APP}/Contents/Resources/"):
                source = ui / name.removeprefix(f"{APP}/Contents/")
                if archive.read(name) != source.read_bytes():
                    raise ValueError("Stale resource: " + name)
    return version


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("core", type=Path, nargs="?", default=ROOT / "build" / "xyzlcu-core")
    args = parser.parse_args()
    version = check_app(args.archive, args.core)
    print(f"PASS {APP} {version}, one app, matching identity, resources and helper")
