#!/usr/bin/env python3
"""Validate and import the user's exact full-resolution brand pack.

Default is read-only. --apply updates only repository source resources, after
a clean working-tree check and backup. It never builds, registers, enables or
installs a Safari extension, changes permissions, or modifies CLI executables.
"""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[2]
BRAND = ROOT / "Assets/Brand"
EXT = ROOT / "Integrations/SafariWebEngine/Extension"
MASTER_SHA = "1b2f849a65965fb93357a582667283ef6ee05c31a6980fa9b10966772e673a1b"
PREVIEW_SHA = "f59e6dacbf440da707fa6ce59141fc016885fca81c4a721164719c308eef2a7e"
SIZES = (16, 32, 48, 64, 96, 128, 256, 512)
SLOTS = tuple((size, scale) for size in (16, 32, 128, 256, 512) for scale in (1, 2))
LIMIT = 24_000_000


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def validate_png(data, size):
    require(len(data) >= 33 and data[:8] == b"\x89PNG\r\n\x1a\n"
            and data[12:16] == b"IHDR", "Invalid PNG signature")
    require(struct.unpack(">IIBB", data[16:26]) == (size, size, 8, 6),
            f"Expected {size}px RGBA PNG")


def read_archive(path):
    required = {"XYZLCU.png": 1254}
    required.update({f"Extension/icons/icon-{n}.png": n for n in SIZES})
    required.update({f"AppIcon.appiconset/icon_{n}x{n}@{s}x.png": n*s for n,s in SLOTS})
    required.update({f"LargeIcon.imageset/large-icon@{s}x.png": 128*s for s in (1,2)})
    expected = set(required) | {"XYZLCU.icns", "AppIcon.appiconset/Contents.json",
                                 "LargeIcon.imageset/Contents.json"}
    with zipfile.ZipFile(path) as archive:
        infos = archive.infolist()
        require(len(infos) == len({x.filename for x in infos})
                and {x.filename for x in infos} == expected | {"manifest.json", "README.txt"},
                "Archive paths do not match the approved pack")
        require(sum(x.file_size for x in infos) <= LIMIT and
                all(not x.is_dir() and (x.external_attr >> 16) & 0o170000 in (0, 0o100000)
                    for x in infos), "Unsafe archive member or size")
        manifest = json.loads(archive.read("manifest.json"))
        require(manifest.get("master_sha256") == MASTER_SHA, "Unexpected master hash")
        records = manifest["files"]
        require(len(records) == len(expected) and {x["path"] for x in records} == expected,
                "Manifest paths do not match")
        data = {name: archive.read(name) for name in expected}
        for record in records:
            value = data[record["path"]]
            require(digest(value) == record["sha256"] and len(value) == record["bytes"],
                    "Resource hash or length mismatch")
    require(digest(data["XYZLCU.png"]) == MASTER_SHA, "Master differs from approved image")
    require(digest(data["Extension/icons/icon-64.png"]) == PREVIEW_SHA,
            "Small icon differs from previously verified source")
    for name,size in required.items():
        validate_png(data[name], size)
    catalog = json.loads(data["AppIcon.appiconset/Contents.json"])
    require(len(catalog["images"]) == len(SLOTS) and
            {(x["size"], x["scale"], x["filename"]) for x in catalog["images"]} ==
            {(f"{n}x{n}", f"{s}x", f"icon_{n}x{n}@{s}x.png") for n,s in SLOTS},
            "Native AppIcon slots are incomplete")
    large = json.loads(data["LargeIcon.imageset/Contents.json"])
    require({(x["scale"],x["filename"]) for x in large["images"]} ==
            {(f"{s}x", f"large-icon@{s}x.png") for s in (1,2)}, "LargeIcon slots differ")
    icns = data["XYZLCU.icns"]
    require(len(icns) >= 8 and icns[:4] == b"icns" and struct.unpack(">I",icns[4:8])[0] == len(icns),
            "Invalid ICNS")
    return data


def apply(data):
    require(not subprocess.check_output(["git", "-C", str(ROOT), "status", "--porcelain"], text=True).strip(),
            "Review existing source changes before importing")
    require(digest((BRAND/"XYZLCU-64.png").read_bytes()) == PREVIEW_SHA,
            "Current preview identity is not the expected source")
    manifest_path = EXT/"manifest.json"
    manifest = json.loads(manifest_path.read_bytes())
    expected = {str(n):f"icon-{n}.png" for n in (16,32,48,64)}
    require(manifest.get("icons") == expected and manifest.get("action",{}).get("default_icon") == expected,
            "Current icon references differ from preview checkpoint")
    output = {}
    for name,value in data.items():
        dst = EXT/Path(name).name if name.startswith("Extension/icons/") else BRAND/name
        output[dst] = value
    output[BRAND/"HostIcon.png"] = data["Extension/icons/icon-512.png"]
    manifest["icons"] = {str(n):f"icon-{n}.png" for n in SIZES}
    manifest["action"]["default_icon"] = {str(n):f"icon-{n}.png" for n in (16,32,48,64)}
    output[manifest_path] = (json.dumps(manifest,indent=2)+"\n").encode()
    for path in output:
        require(not path.is_symlink() and (not path.exists() or path.is_file())
                and not any(p.is_symlink() for p in path.parents if p != ROOT),
                f"Unsafe destination: {path}")
    build = ROOT/"build"
    build.mkdir(exist_ok=True)
    backup = Path(tempfile.mkdtemp(prefix="full-brand-backup-",dir=build))
    for path in output:
        if path.is_file():
            dst = backup/path.relative_to(ROOT)
            dst.parent.mkdir(parents=True,exist_ok=True)
            shutil.copy2(path,dst)
    print("Backup:", backup, flush=True)
    for path,value in output.items():
        path.parent.mkdir(parents=True,exist_ok=True)
        # Write only exact validated destinations; preserve the original backup.
        with tempfile.NamedTemporaryFile(dir=path.parent,prefix=".brand-",delete=False) as temporary:
            temporary.write(value)
            temporary_path=Path(temporary.name)
        temporary_path.chmod(0o644)
        temporary_path.replace(path)
        require(digest(path.read_bytes()) == digest(value), "Post-write hash mismatch")
    print("Full-resolution source resources imported. Rebuild and verify the signed lab separately.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive",type=Path)
    parser.add_argument("--apply",action="store_true")
    args = parser.parse_args()
    try:
        data = read_archive(args.archive)
        print("Approved full icon archive verified:",len(data),"resources")
        if args.apply:
            apply(data)
    except (OSError, ValueError, KeyError, TypeError, zipfile.BadZipFile, subprocess.SubprocessError) as error:
        raise SystemExit(f"Full icon import stopped: {error}") from error


if __name__ == "__main__":
    main()
