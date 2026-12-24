#!/usr/bin/env python3
"""Two disposable child processes, inherited private socketpair, synthetic identity."""
import argparse
import socket
import subprocess
import uuid
from pathlib import Path


def exercise(executable, scenario, expected_client, expected_agent):
    children = []
    a, b = socket.socketpair(socket.AF_UNIX, socket.SOCK_STREAM)
    session = str(uuid.uuid4())
    try:
        for role, sock in (("agent", a), ("client", b)):
            children.append(subprocess.Popen(
                [str(executable), role, str(sock.fileno()), session, scenario],
                pass_fds=(sock.fileno(),), stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True))
        a.close()
        b.close()
        assert children[0].pid != children[1].pid
        for child, expected in zip(children, (expected_agent, expected_client)):
            stdout, stderr = child.communicate(timeout=8)
            if child.returncode != 0 or stdout.strip() != expected:
                raise RuntimeError(f"{scenario}: {child.returncode}: {stdout.strip()} {stderr.strip()}")
        print(f"PASS {scenario}: distinct child processes")
    finally:
        a.close()
        b.close()
        for child in children:
            if child.poll() is None:
                child.kill()
            child.communicate()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("fixture", type=Path)
    args = parser.parse_args()
    executable = args.fixture.resolve(strict=True)
    for scenario, client, agent in (
        ("normal", "PASS client consumed once", "PASS agent sent normal"),
        ("duplicate", "PASS client refused duplicate", "PASS agent sent duplicate"),
        ("wrong", "PASS client refused mismatch", "PASS agent sent wrong"),
        ("disconnect", "PASS client disconnected", "PASS agent disconnected"),
    ):
        exercise(executable, scenario, client, agent)
    print("4 PASS / 0 FAIL; synthetic endpoint identity, no GUI operations")


if __name__ == "__main__":
    main()
