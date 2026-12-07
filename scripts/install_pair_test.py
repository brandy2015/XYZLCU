#!/usr/bin/env python3
"""Real macOS filesystem swaps and signing checks, confined to a temporary prefix."""
import concurrent.futures
import fcntl
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

import install_pair as installer

ROOT = Path(__file__).resolve().parents[1]
NAMES = installer.NAMES


def run(*args):
    return subprocess.check_output(args, text=True, stderr=subprocess.PIPE,
                                   env=dict(os.environ, XYZLCU_DAEMON="0")).strip()


def signed_pair(root, label):
    pair = root / label
    pair.mkdir()
    for name in NAMES:
        src = pair / "fixture.c"
        flag, prefix = ("--client-version", "xyzlcu-client") if name == "xyzlcu" else ("--version", "xyzlcu")
        src.write_text(f'''#include <stdio.h>
#include <string.h>
int main(int argc, char **argv) {{
    if (argc == 2 && strcmp(argv[1], "{flag}") == 0) puts("{prefix} {label}");
    else puts("{label}-{name}");
}}
''')
        run("cc", src, "-o", pair / name)
        run("codesign", "-f", "-s", "-", "-i", "test.xyzlcu." + name, pair / name)
    return pair


def check_public(bin_dir, label):
    for name in NAMES:
        assert run(bin_dir / name) == label + "-" + name


def interrupted(source, dest, boundary):
    # Kill real child processes at deterministic boundaries, including after an
    # exchange but before cleanup. There are no failpoints in the installer.
    pid = os.fork()
    if pid == 0:
        if boundary == "migration":
            original = os.replace

            def replace_once(*args):
                original(*args)
                os._exit(91)

            os.replace = replace_once
        else:
            original = installer.exchange

            def interrupted_swap(*args):
                if boundary == "after":
                    original(*args)
                os._exit(91)

            installer.exchange = interrupted_swap
        installer.install(source, dest)
        os._exit(1)
    _, status = os.waitpid(pid, 0)
    assert os.waitstatus_to_exitcode(status) == 91


def cli_install(source, dest):
    return run("python3", ROOT / "scripts/install_pair.py", "--from-build", source, "--bin-dir", dest)


def expect_failure(op, contains):
    try:
        op()
    except (ValueError, OSError) as exc:
        assert contains in str(exc), exc
    else:
        raise AssertionError("installation unexpectedly succeeded")


def main():
    with tempfile.TemporaryDirectory(prefix="xyzlcu install test ") as tmp:
        root = Path(tmp)
        old = signed_pair(root, "old")
        new = signed_pair(root, "new")
        dest = root / "bin"
        dest.mkdir()
        unrelated = dest / "unrelated-cli"
        unrelated.write_text("keep")
        for name in NAMES:
            shutil.copy2(old / name, dest / name)

        interrupted(new, dest, "migration")
        check_public(dest, "old")
        interrupted(new, dest, "before")
        check_public(dest, "old")
        interrupted(new, dest, "after")
        check_public(dest, "new")
        assert installer.install(new, dest) == "already installed"
        assert not list((dest / installer.PRIVATE_DIR).glob(".stage-*"))
        assert installer.install(None, dest, rollback=True) == "rolled back"
        check_public(dest, "old")
        installer.install(None, dest, rollback=True)
        check_public(dest, "new")
        assert unrelated.read_text() == "keep"

        sources = [old, new, old, new, old, new]
        with concurrent.futures.ThreadPoolExecutor(max_workers=len(sources)) as pool:
            list(pool.map(cli_install, sources, [dest] * len(sources)))
        winner = run(dest / NAMES[0]).split("-")[0]
        check_public(dest, winner)
        installer.install(None, dest, rollback=True)
        check_public(dest, "new" if winner == "old" else "old")

        incomplete = root / "incomplete"
        incomplete.mkdir()
        shutil.copy2(old / NAMES[0], incomplete / NAMES[0])
        installer.install(new, incomplete)
        check_public(incomplete, "new")
        expect_failure(lambda: installer.install(None, incomplete, rollback=True), "no complete previous")

        invalid = root / "unsigned"
        shutil.copytree(old, invalid)
        run("codesign", "--remove-signature", invalid / NAMES[0])
        expect_failure(lambda: installer.install(invalid, dest), "not signed")
        check_public(dest, "new" if winner == "old" else "old")
        mixed = root / "mixed"
        shutil.copytree(old, mixed)
        shutil.copy2(new / "xyzlcu", mixed / "xyzlcu")
        expect_failure(lambda: installer.install(mixed, dest), "release version mismatch")
        check_public(dest, "new" if winner == "old" else "old")

        # macOS supplies signed system binaries, so no keychain setup is needed
        # to verify that ad-hoc code cannot replace an existing signed identity.
        signed = root / "trusted"
        signed.mkdir()
        for name in NAMES:
            shutil.copy("/bin/ls", signed / name)
        expect_failure(lambda: installer.install(new, signed), "signing identity changed")
        assert not (signed / NAMES[0]).is_symlink()
        assert (signed / NAMES[0]).read_bytes() == Path("/bin/ls").read_bytes()

        guarded = root / "scheduler guard"
        guarded.mkdir(mode=0o700)
        for lock_name in ("scheduler.sock.lock", "scheduler.lock"):
            fd = os.open(guarded / lock_name, os.O_CREAT | os.O_RDWR, 0o600)
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                def attempt():
                    with installer.scheduler_install_guard(guarded):
                        raise AssertionError("active lease bypassed")
                expect_failure(attempt, "retains its lease")
            finally:
                os.close(fd)
            # Refusal releases any earlier lock acquired by the installer.
            with installer.scheduler_install_guard(guarded):
                pass
        with installer.scheduler_install_guard(guarded):
            for name in ("scheduler.sock.lock", "scheduler.lock"):
                fd = os.open(guarded / name, os.O_RDWR)
                try:
                    expect_failure(lambda: fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB), "Resource temporarily unavailable")
                finally:
                    os.close(fd)
        invalid_root = root / "symlink state"
        invalid_root.symlink_to(guarded, target_is_directory=True)
        def invalid_guard():
            with installer.scheduler_install_guard(invalid_root):
                raise AssertionError("symlink accepted")
        expect_failure(invalid_guard, "owned and private")
        print("PASS: scheduler service/batch leases protect default install and rollback; failed acquisition releases prior lease")

        state = root / "scheduler state"
        history = state / "scheduler-history"
        archive = state / "scheduler-archive"
        history.mkdir(parents=True); archive.mkdir()
        installer.guard_scheduler_downgrade("0.14.0", state)
        record = history / "batch.json"
        record.write_text('{"tasks":[{"state":"not_started_cancelled"}]}')
        expect_failure(lambda: installer.guard_scheduler_downgrade("0.14.0", state), "downgrade blocked")
        installer.guard_scheduler_downgrade("0.14.1", state)
        record.unlink()
        (archive / "batch.json").write_text("{}")
        expect_failure(lambda: installer.guard_scheduler_downgrade("0.14.0", state), "archived scheduler IDs")
        assert (archive / "batch.json").read_text() == "{}"
        checkpoint = state / "scheduler-queue-test.json"
        checkpoint.write_text('{"schema":1,"rows":[]}')
        expect_failure(lambda: installer.guard_scheduler_downgrade("0.14.1", state), "queue checkpoints")
        installer.guard_scheduler_downgrade("0.14.2", state)
        assert checkpoint.read_text() == '{"schema":1,"rows":[]}'
        print("PASS: checkpoint downgrade refusal preserves state")

        real = root / "real bin"
        installer.install(ROOT / "build", real)
        exported = Path(json.loads(run(real / "xyzlcu", "mcp-config"))["mcpServers"]["xyzlcu"]["command"])
        assert exported.is_absolute() and exported.samefile(real / "xyzlcu-core")
        old_path = exported
        installer.install(new, real)
        assert run(old_path) == "new-xyzlcu-core"
        installer.install(None, real, rollback=True)
        assert Path(json.loads(run(real / "xyzlcu-core", "mcp-config"))["mcpServers"]["xyzlcu"]["command"]) == exported
        assert "xyzlcu " in run(old_path, "--version")
    print("PASS: legacy migration, interruption before/after switch, retry, pair rollback, unrelated file, concurrent installers, incomplete install, signature validation, mismatched release, signing identity, stable MCP path")


if __name__ == "__main__":
    main()
