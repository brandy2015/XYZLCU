#!/usr/bin/env python3
"""Benchmark complete old and new production diffRects implementations on synthetic frames."""
import argparse
import hashlib
import json
from pathlib import Path
import platform
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
MAIN = Path("Sources/xyzlcu/main.swift")
REFERENCE = Path("scripts/fixtures/ScreenshotDiffReference.swift")
REFERENCE_SHA256 = "2c0664977dcefd0bf600f186bd79e96bf4aab6b5b445b898223581a80dd8b840"
REFERENCE_PIXELS_SHA256 = "359b624015ff51c3f569a5954c4ba69eecd9d3109f0ab7c4fece9f0b6ca71ebc"


def declaration(source, begin):
    start = source.index("\n" + begin) + 1
    end = source.index("\n}\n", start) + 3
    return source[start:end]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    old = (ROOT / REFERENCE).read_text()
    new = (ROOT / MAIN).read_text()
    old_diff = declaration(old, "func diffRects(")
    new_diff = declaration(new, "func diffRects(")
    pixels = declaration(new, "final class Pixels {")
    reference_hash = hashlib.sha256(old_diff.encode()).hexdigest()
    if reference_hash != REFERENCE_SHA256:
        raise ValueError("The reference algorithm no longer matches the recorded baseline")
    if hashlib.sha256(pixels.encode()).hexdigest() != REFERENCE_PIXELS_SHA256:
        raise ValueError("Pixels changed; the benchmark must account for the new layout")
    target = platform.machine() + "-apple-macos13"
    with tempfile.TemporaryDirectory(prefix="xyzlcu-diff-bench-") as tmp:
        work = Path(tmp)
        paired = work / "ProductionAlgorithms.swift"
        paired.write_text("import Foundation\nimport CoreGraphics\n" + pixels + "\n"
                          + old_diff.replace("func diffRects(", "func referenceDiffRects(", 1) + "\n" + new_diff)
        executable = work / "benchmark"
        subprocess.run(["swiftc", "-O", "-wmo", "-target", target, "-module-cache-path", work / "module-cache",
                        ROOT / "Sources/xyzlcu/ScreenshotDiff.swift", paired,
                        ROOT / "scripts/bench_screenshot_diff.swift", "-o", executable], check=True)
        cases = json.loads(subprocess.check_output([executable], text=True))
    report = {"scope": "complete diffRects including change detection and rectangle grouping, synthetic prebuilt Pixels",
              "referenceSource": REFERENCE.as_posix(), "referenceFunctionSha256": reference_hash,
              "candidateFunctionSha256": hashlib.sha256(new_diff.encode()).hexdigest(),
              "target": target, "compilerFlags": ["-O", "-wmo"], "layout": "8-bit RGBX, tightly packed, stride=4*width",
              "warmupPairs": 4, "alternatingOrder": True, "validatedCases": 25, "cases": cases}
    output = json.dumps(report, indent=2) + "\n"
    if args.report:
        args.report.write_text(output)
    else:
        print(output, end="")


if __name__ == "__main__":
    main()
