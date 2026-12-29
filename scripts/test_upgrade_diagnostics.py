#!/usr/bin/env python3
"""Check a local release fixture and the app runner. Never install an update."""
import argparse
import fcntl
import json
import os
from pathlib import Path
import shutil
import stat
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parent.parent
AGENT = ROOT / "Integrations/AgentControlCenter"
PROOF = ROOT / "Sources/IdentityProof"
KEYS = "missing launch output active usage network verification installation status uncertain".split()


def require(ok, message):
    if not ok:
        raise AssertionError(message)


def check_cli(root, core):
    source = root / "release.json"
    cache = root / "cli-state/status.json"
    release = {"tag_name": "v8.7.6", "html_url": source.as_uri(), "body": "fixture",
               "assets": [{"name": "xyzlcu-v8.7.6-macos-universal.zip",
                           "browser_download_url": (root / "absent.zip").as_uri()}]}
    env = dict(HOME=str(root), CFFIXED_USER_HOME=str(root), PATH="/usr/bin:/bin", TMPDIR=str(root) + "/",
               XYZLCU_DAEMON="0", XYZLCU_SOCKET=str(root / "none.sock"),
               XYZLCU_UPDATE_CACHE_PATH=str(cache), XYZLCU_UPDATE_API_URL=source.as_uri())

    def run(code=0, args=("--check", "--json")):
        result = subprocess.run([core, "update", *args], cwd=root, env=env,
                                capture_output=True, timeout=10, text=True)
        require(result.returncode == code, f"unexpected check exit {result.returncode}")
        obj = json.loads(result.stdout)
        require(obj["ok"] is (code == 0), "status and check outcome disagree")
        return obj

    source.write_text(json.dumps(release))
    require(run()["cacheWrite"] == "saved", "missing save receipt")
    require(stat.S_IMODE(cache.stat().st_mode) == 0o600, "non-private status cache")
    before = cache.read_bytes()
    require(json.loads(before)["latestVersion"] in ("8.7.6", "v8.7.6"), "wrong local fixture")
    source.write_text(json.dumps(dict(release, body="x" * 1_048_576)))
    require(run()["cacheWrite"] == "too_large" and before == cache.read_bytes(), "oversize erased cache")
    source.write_text(json.dumps(release))
    owned = cache.with_suffix(".preserved")
    cache.rename(owned)
    cache.symlink_to(owned)
    require(run()["cacheWrite"] == "failed" and cache.is_symlink() and before == owned.read_bytes(),
            "unsafe destination was followed")
    cache.unlink()
    owned.rename(cache)
    source.write_text('{"draft":true}')
    failure = run(1)
    require(failure["code"] == "UPDATE_NETWORK_ERROR" and failure["cacheWrite"] == "saved"
            and json.loads(cache.read_bytes()).get("error"), "missing failed-check record")
    before = cache.read_bytes()
    usage = run(2, ("--fixture-unknown-option",))
    require(usage["code"] == "UPDATE_USAGE_ERROR" and usage["cacheWrite"] == "not_attempted"
            and before == cache.read_bytes(), "argument failure changed cache")
    require(set(cache.parent.iterdir()) == {cache}, "unexpected cache artifacts")
    print("PASS: CLI local release, four cache outcomes and failed-check receipt")


def translations():
    files = sorted((AGENT / "Resources").glob("*.lproj/Localizable.strings"))
    require(len(files) == 12, "missing localizations")
    prefix = "menu.updates.failure."
    for path in files:
        obj = json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-", path]))
        for suffix in KEYS:
            label = obj[prefix + suffix]
            require(label.strip() and "\n" not in label, path)
            require(label.count("%") == (1 if suffix == "status" else 0), path)
            if suffix == "status":
                require("%d" in label, path)
    print("PASS: all 12 languages include finite messages and a numeric exit code")


def check_monitor(root, env):
    # Use the app's real MainActor monitor and language loader. Compile the
    # fixture in its own bundle without the app's entry point or services.
    contents = root / "Monitor.app/Contents"
    contents.mkdir(parents=True)
    shutil.copyfile(AGENT / "Info.plist", contents / "Info.plist")
    for name, value in [("CFBundleIdentifier", "com.xyztech.xyzlcu.upgrade-fixture"),
                        ("CFBundleExecutable", "Monitor")]:
        subprocess.run(["plutil", "-replace", name, "-string", value, contents / "Info.plist"], check=True)
    for path in (AGENT / "Resources").glob("*.lproj"):
        shutil.copytree(path, contents / "Resources" / path.name)
    binary = contents / "MacOS/Monitor"
    binary.parent.mkdir()
    combined = root / "Combined.swift"
    combined.write_text((AGENT / "UpdateMonitor.swift").read_text() + "\n" +
                        (ROOT / "scripts/fixtures/UpgradeMonitorFixture.swift").read_text())
    subprocess.run(["xcrun", "swiftc", "-parse-as-library", "-swift-version", "6", "-warnings-as-errors",
                    "-target", os.uname().machine + "-apple-macos13",
                    PROOF / "StrictJSON.swift", PROOF / "UpgradeDiagnostics.swift", PROOF / "UpdatePolicy.swift",
                    AGENT / "UpgradeRunner.swift", AGENT / "L10n.swift", combined, "-o", binary], check=True, timeout=120)
    subprocess.run([binary], env=dict(env, XYZLCU_UPDATE_CACHE_PATH=str(root / "cache.json")), check=True, timeout=12)


def check(root):
    source, host = root / "Check.swift", root / "Check"
    source.write_text(r'''
import Foundation
@main enum Check {
    static func main() {
        // Resolve only the stub next to this temporary source. No search path.
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let command = root.appendingPathComponent("fixture 'cli' $value").path
        let directory = root.appendingPathComponent("state").path
        if let failure = AgentUpgradeRunner.run(cli: command, directory: directory) {
            if case let .status(code) = failure { print("status \(code)") }
            else { print(failure.localizationKey) }
        } else { print("ok") }
    }
}
''')
    subprocess.run(["xcrun", "swiftc", "-parse-as-library", "-swift-version", "6", "-warnings-as-errors",
                    "-target", os.uname().machine + "-apple-macos13",
                    PROOF / "StrictJSON.swift", PROOF / "UpgradeDiagnostics.swift", PROOF / "UpdatePolicy.swift",
                    AGENT / "UpgradeRunner.swift", source, "-o", host], check=True, timeout=120)
    cli, state = root / "fixture 'cli' $value", root / "state"
    log, marker = state / "last-upgrade.json", root / "calls"
    env = dict(HOME=str(root), CFFIXED_USER_HOME=str(root), PATH="/usr/bin:/bin", TMPDIR=str(root) + "/")

    def stub(body):
        cli.write_text("#!/bin/sh\nset -eu\n"
                       '[ "$#" = 3 ] && [ "$1" = upgrade ] && [ "$2" = --yes ] && [ "$3" = --json ] || exit 86\n'
                       'printf "x" >> "$HOME/calls"\n' + body + "\n")
        cli.chmod(0o700)

    def result():
        completed = subprocess.run([host], env=env, capture_output=True, text=True, check=True, timeout=10)
        require(not completed.stderr and "SAMPLE-PRIVATE" not in completed.stdout, "raw diagnostic disclosed")
        return completed.stdout.strip().removeprefix("menu.updates.failure.")

    stub("echo success")
    require(result() == "ok" and log.read_text() == "success\n", "successful fixture")
    require(stat.S_IMODE(log.stat().st_mode) == 0o600, "log must be private")
    require(marker.read_text() == "x", "successful fixture invoked more than once")
    print("PASS: direct CLI argv, quoted path, detached child and private output")
    previous = log.read_bytes()
    cli.unlink()
    require(result() == "launch" and log.read_bytes() == previous, "spawn failure lost previous log")
    require(set(state.iterdir()) == {log}, "unpublished staging file left behind")
    print("PASS: failed launch preserves existing output and clears only its own staging file")
    payload = json.dumps({"ok": False, "code": "UPDATE_NETWORK_ERROR", "error": "SAMPLE-PRIVATE"}, indent=2)
    stub("echo 'error: SAMPLE-PRIVATE' >&2\ncat <<'JSON'\n" + payload + "\nJSON\nexit 1")
    require(result() == "network", "pretty JSON and stderr classification")
    previous_calls = marker.read_text()
    check_monitor(root, env)
    require(marker.read_text() == previous_calls + "x", "monitor invoked an unexpected child")
    stub("echo 'SAMPLE-PRIVATE' >&2\nexit 37")
    require(result() == "status 37", "unstructured text was not reduced to status")
    stub("dd if=/dev/zero bs=65536 count=8 2>/dev/null\nexit 1")
    require(result() == "status 1" and log.stat().st_size == 524288, "oversized output")
    print("PASS: both streams, pretty JSON, arbitrary stderr and over-budget output")
    calls = marker.read_text()
    target = root / "untouched"
    target.write_text("untouched")
    log.unlink()
    log.symlink_to(target)
    require(result() == "output", "symlink accepted")
    log.unlink()
    os.link(target, log)
    require(result() == "output", "hard link accepted")
    log.unlink()
    log.mkdir()
    (log / "payload").write_text("preserve")
    require(result() == "output" and (log / "payload").read_text() == "preserve", "nonempty directory changed")
    (log / "payload").unlink()
    log.rmdir()
    os.mkfifo(log)
    require(result() == "output", "named pipe accepted")
    log.unlink()
    state.rmdir()
    state.symlink_to(root)
    require(result() == "output", "symlinked directory accepted")
    state.unlink()
    state.mkdir(mode=0o700)
    state.chmod(0o777)
    require(result() == "output", "writable parent accepted")
    state.chmod(0o700)
    require(marker.read_text() == calls and target.read_text() == "untouched", "unsafe path launched or changed data")
    print("PASS: unsafe logs and directories refuse before launch without altering fixture data")
    log.write_text("old")
    with log.open("r") as held:
        fcntl.flock(held, fcntl.LOCK_EX | fcntl.LOCK_NB)
        require(result() == "active" and marker.read_text() == calls, "active output lease ignored")
    stub("echo ready > \"$HOME/ready\"\n"
         "n=0\nwhile [ ! -f \"$HOME/finish\" ]; do n=$((n+1)); [ $n -lt 100 ] || exit 23; sleep 0.05; done\n"
         "cat <<'JSON'\n" + payload + "\nJSON\nexit 1")
    before = log.stat().st_ino
    with subprocess.Popen([host], env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) as first:
        try:
            end = time.monotonic() + 4
            while time.monotonic() < end and (not (root / "ready").exists() or log.stat().st_ino == before):
                time.sleep(0.02)
            require((root / "ready").exists() and log.stat().st_ino != before, "child did not publish")
            require(result() == "active" and marker.read_text() == calls + "x", "second installer launched")
            other = root / "replacement"
            other.write_text(payload.replace("UPDATE_NETWORK_ERROR", "UPDATE_INSTALL_FAILED"))
            other.replace(log)
        finally:
            (root / "finish").touch()
            out, err = first.communicate(timeout=10)
        require(first.returncode == 0 and not err and out.strip() == "menu.updates.failure.network",
                "receipt did not follow original descriptor")
    require("UPDATE_INSTALL_FAILED" in log.read_text(), "replacement overwritten")
    require(set(state.iterdir()) == {log}, "unexpected output artifacts")
    print("PASS: contention, one child, path replacement and pinned readback")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--core", type=Path, default=ROOT / ".build/debug/xyzlcu-core",
                        help="locally built xyzlcu-core for file-only update checks")
    args = parser.parse_args()
    translations()
    with tempfile.TemporaryDirectory(prefix="xyzlcu-upgrade-test-") as tmp:
        directory = Path(tmp).resolve()
        check_cli(directory, args.core.resolve(strict=True))
        check(directory)
