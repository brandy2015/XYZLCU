#!/usr/bin/env python3
"""Repeatable, non-interactive checks for a caller-pinned development probe."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import stat
import subprocess
import sys
import tempfile

BUNDLE = "com.xyztech.xyzlcu.agent.probe"
PROGRAM = "XYZLCUAgentProbe"
REPORT = "identity-report.json"
PERMISSIONS = ("accessibility", "screenRecording", "inputMonitoring")


class CheckFailed(Exception):
    pass


def require(ok, label):
    if not ok:
        raise CheckFailed(label)


def run(args, code=0, timeout=12, cwd=None):
    p = subprocess.run(args, stdin=subprocess.DEVNULL, capture_output=True,
                       timeout=timeout, cwd=cwd)
    require(p.returncode == code, f"unexpected exit {p.returncode}, expected {code}")
    return p.stdout, p.stderr


def verified_binary(app, expected):
    require(app.is_absolute() and not app.is_symlink() and app.is_dir(), "app path")
    app = app.resolve(strict=True)
    program = app / "Contents" / "MacOS" / PROGRAM
    require(program.resolve(strict=True) == program and program.is_file(), "nonlocal executable")
    actual = hashlib.sha256(program.read_bytes()).hexdigest()
    require(re.fullmatch("[0-9a-f]{64}", expected) and actual == expected, "SHA-256 mismatch")
    run(["/usr/bin/codesign", "--verify", "--strict", "--all-architectures", app])
    _, details = run(["/usr/bin/codesign", "-dvv", app])
    lines = details.decode().splitlines()
    require(f"Identifier={BUNDLE}" in lines and
            any(line.startswith("Authority=Apple Development:") for line in lines),
            "not the signed development probe")
    with (app / "Contents" / "Info.plist").open("rb") as info:
        plist = plistlib.load(info)
    require(plist.get("CFBundleIdentifier") == BUNDLE and
            plist.get("CFBundleExecutable") == PROGRAM and
            plist.get("LSUIElement") is True, "wrong app or activation policy")
    archs, _ = run(["/usr/bin/lipo", "-archs", program])
    require(set(archs.decode().split()) == {"arm64", "x86_64"}, "unexpected architectures")
    return program


def validate_report(raw, mode, program):
    require(0 < len(raw) <= 64 * 1024, "report size")
    result = json.loads(raw)
    require(isinstance(result, dict) and type(result.get("schema")) is int and
            result["schema"] == 1 and result.get("launchMode") == mode, "report schema or mode")
    require(result.get("passiveCheckOnly") is True and
            result.get("permissionAttributionVerified") is False, "unsafe report claim")
    require(result.get("bundleIdentifier") == BUNDLE and
            result.get("executablePath") == str(program), "wrong report origin")
    require(type(result.get("uid")) is int and result["uid"] == os.getuid() and
            type(result.get("pid")) is int and result["pid"] > 0 and
            type(result.get("parentPID")) is int and result["parentPID"] >= 0,
            "wrong report owner or process")
    require(all(type(result.get(key)) is bool for key in PERMISSIONS), "missing preflight values")
    signing = result.get("signing")
    require(isinstance(signing, dict) and type(signing.get("status")) is int and
            signing["status"] == 0 and signing.get("identifier") == BUNDLE and
            all(isinstance(signing.get(k), str) and signing[k].strip()
                for k in ("teamIdentifier", "designatedRequirement")), "invalid signing report")
    return result


def check(app, expected, launch, components):
    results = []

    def passed(label):
        results.append(label)
        print("PASS", label)

    program = verified_binary(app, expected)
    passed("pinned universal Apple Development app")
    out, _ = run([program, "--guide-selftest"])
    require(out.startswith(b"PASS:"), "mock guide policy")
    passed("injected permission policy (mock only)")
    out, _ = run([program, "--check"])
    direct = validate_report(out, "direct", program)
    passed("passive direct report")
    with tempfile.TemporaryDirectory(prefix="xyzlcu-probe-") as root:
        base = Path(root).resolve()
        fresh = base / "fresh"
        fresh.mkdir(mode=0o700)
        public = base / "not-private"
        public.mkdir()
        public.chmod(0o755)
        link = base / "linked"
        link.symlink_to(fresh, target_is_directory=True)
        existing = base / REPORT
        existing.write_bytes(b"preserve")
        # Never supply --guide, a public destination outside our fixture, or
        # any permission-requesting option. Each refusal must be exit 2.
        for label, args in (
            ("missing arguments", []),
            ("unknown option", ["--invalid"]),
            ("extra argument", ["--check", "extra"]),
            ("missing report destination", ["--launch-report"]),
            ("relative report", ["--launch-report", "fresh/" + REPORT]),
            ("wrong report name", ["--launch-report", fresh / "other.json"]),
            ("missing directory", ["--launch-report", base / "absent" / REPORT]),
            ("non-private parent", ["--launch-report", public / REPORT]),
            ("symlink parent", ["--launch-report", link / REPORT]),
            ("existing report", ["--launch-report", existing]),
        ):
            stdout, _ = run([program, *args], code=2, cwd=base)
            require(not stdout and not any(fresh.iterdir()) and not any(public.iterdir()) and
                    not (base / "absent").exists() and existing.read_bytes() == b"preserve",
                    "refusal had side effects")
            passed("refused " + label)

        if launch:
            target = fresh / REPORT
            # Background, separate instance of this exact accessory app only.
            # Wait for its exit; never infer success from the open command.
            run(["/usr/bin/open", "-g", "-n", "-W", app, "--args",
                 "--launch-report", target], timeout=20)
            info = target.lstat()
            require(stat.S_ISREG(info.st_mode) and info.st_uid == os.getuid() and
                    info.st_nlink == 1 and 0 < info.st_size <= 64 * 1024, "unexpected report file")
            indirect = validate_report(target.read_bytes(), "application", program)
            require(direct["signing"] == indirect["signing"] and direct["pid"] != indirect["pid"],
                    "launch identity mismatch")
            passed("separate Launch Services report and signing identity")
            # Attribution, grants and successful operations are not implied.
            print("Preflight comparison:", "same" if all(
                direct[k] == indirect[k] for k in PERMISSIONS) else "different")
        else:
            print("SKIP Launch Services (add --launch-services for a passive background instance)")
        if components:
            here = Path(__file__).resolve().parent
            test = base / "check-guide"
            run(["/usr/bin/xcrun", "swiftc", "-swift-version", "6", "-parse-as-library",
                 "-import-objc-header", "PermissionRequestBridge.h", "PermissionGuide.swift",
                 "GuideComponentChecks.swift", "-o", test], cwd=here, timeout=120)
            stdout, _ = run([test])
            require(stdout.startswith(b"PASS:"), "offscreen AppKit checks")
            passed("working-tree AppKit components (mock policy, not the signed app)")
        else:
            print("SKIP working-tree components (add --guide-components to compile and test)")
    skipped = int(not launch) + int(not components)
    print(f"{len(results)} PASS / {skipped} SKIP / 0 FAIL; real permissions not verified")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path, help="absolute path to your verified development .app")
    parser.add_argument("--sha256", required=True, help="trusted SHA-256 of the Mach-O executable")
    parser.add_argument("--launch-services", action="store_true", help="also start a passive accessory instance")
    parser.add_argument("--guide-components", action="store_true",
                        help="compile and exercise current source with an injected policy, offscreen")
    options = parser.parse_args()
    try:
        check(options.app, options.sha256, options.launch_services, options.guide_components)
        return 0
    except (CheckFailed, OSError, ValueError, plistlib.InvalidFileException,
            subprocess.TimeoutExpired) as error:
        # Do not include process output, report contents, paths, or team details.
        print("FAIL", str(error) if isinstance(error, CheckFailed) else type(error).__name__,
              file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
