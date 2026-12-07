#!/usr/bin/env python3
"""Local XYZLCU scheduler client. No automatic retry after submission."""
import argparse
import json
import os
from pathlib import Path
import socket
import stat
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="op", required=True)
    submit = commands.add_parser("submit")
    submit.add_argument("plan", type=Path)
    reattach = commands.add_parser("reattach")
    reattach.add_argument("plan", type=Path)
    commands.add_parser("status")
    commands.add_parser("stop")
    commands.add_parser("suspend")
    commands.add_parser("pause")
    commands.add_parser("resume")
    cancel = commands.add_parser("cancel-queued")
    cancel.add_argument("batch_id")
    args = parser.parse_args()
    request = {"op": args.op}
    if args.op == "cancel-queued":
        request["batch_id"] = args.batch_id
    sent = False
    try:
        if args.op in ("submit", "reattach"):
            with args.plan.open("rb") as stream:
                data = stream.read(262145)
            if len(data) > 262144:
                raise ValueError("plan exceeds 256 KiB")
            request["plan"] = json.loads(data)
        root = Path.home() / ".xyzlcu"
        path = root / "scheduler.sock"
        folder = root.lstat()
        endpoint = path.lstat()
        if (not stat.S_ISDIR(folder.st_mode) or folder.st_uid != os.getuid()
                or folder.st_mode & 0o077 or not stat.S_ISSOCK(endpoint.st_mode)
                or endpoint.st_uid != os.getuid() or endpoint.st_mode & 0o077):
            raise ValueError("not an owned private scheduler socket")
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as connection:
            connection.settimeout(5)
            connection.connect(str(path))
            sent = True
            connection.sendall(json.dumps(request, separators=(",", ":")).encode())
            connection.shutdown(socket.SHUT_WR)
            response = bytearray()
            while True:
                chunk = connection.recv(8192)
                if not chunk:
                    break
                response.extend(chunk)
                if len(response) > 65536:
                    raise ValueError("response exceeds limit")
        result = json.loads(response)
        if not isinstance(result, dict) or not isinstance(result.get("ok"), bool):
            raise ValueError("invalid service response")
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return 0 if result["ok"] else 1
    except (OSError, ValueError) as error:
        print(json.dumps({"ok": False, "error": str(error),
                          "outcomeUncertain": sent, "retrySafe": False}), file=sys.stderr)
        return 6


if __name__ == "__main__":
    sys.exit(main())
