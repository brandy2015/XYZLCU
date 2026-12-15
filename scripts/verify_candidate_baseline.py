#!/usr/bin/env python3
"""Read-only committed source version and release ancestry verification."""
import argparse
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
VERSION = r"\d+\.\d+\.\d+(?:-rc\.\d+)?"
SOURCE_VERSION = r"\d+\.\d+\.\d+(?:-(?:rc|dev)\.\d+)?"
CORE = ("Sources", "Package.swift", "build.sh", "scripts/install_pair.py")


def git(*args):
    return subprocess.check_output(
        ["git", "-C", str(ROOT), *args], text=True
    ).strip()


def source_version(ref, path, pattern):
    matches = re.findall(pattern, git("show", f"{ref}:{path}"), re.MULTILINE)
    if len(matches) != 1 or not re.fullmatch(SOURCE_VERSION, matches[0]):
        raise ValueError(f"Cannot identify a single release version in {path}")
    return matches[0]


def inspect(ref):
    if git("rev-parse", "--is-shallow-repository") != "false":
        raise ValueError("Full Git history required")
    commit = git("rev-parse", "--verify", "--end-of-options", ref + "^{commit}")
    tags = [
        tag for tag in git("for-each-ref", "--format=%(refname:short)", "refs/tags").splitlines()
        if re.fullmatch("v" + VERSION, tag)
    ]
    if not tags:
        raise ValueError("No local release tags; fetch and inspect intended refs separately")
    releases = {}
    for tag in tags:
        tip = git("rev-parse", "--verify", tag + "^{commit}")
        result = subprocess.run(
            ["git", "-C", str(ROOT), "merge-base", "--is-ancestor", tip, commit],
            check=False,
        )
        if result.returncode != 0:
            raise ValueError(f"Release tag is not proven to be an ancestor: {tag}")
        releases[tag] = tip
    client = source_version(commit, "Sources/client/xyzlcu.c",
                            r'^#define VERSION "([^"]+)"$')
    core = source_version(commit, "Sources/xyzlcu/main.swift",
                          r'^let version = "([^"]+)"$')
    if client != core:
        raise ValueError(f"Core/client version mismatch: {core} vs {client}")
    manifest = json.loads(git("show", f"{commit}:Integrations/SafariWebEngine/Extension/manifest.json"))
    lab = manifest.get("version")
    if not isinstance(lab, str) or not re.fullmatch(r"\d+\.\d+\.\d+", lab):
        raise ValueError("Invalid Safari Lab manifest version")
    tag = "v" + core
    tagged_commit = releases.get(tag)
    preview_commit = None
    # A published development preview also reserves its version. It is not
    # required to be an ancestor of stable/main or any unrelated branch.
    if re.fullmatch(r"\d+\.\d+\.\d+-dev\.[1-9]\d*", core):
        if tag in git("tag", "--list", tag).splitlines():
            preview_commit = git("rev-parse", "--verify", tag + "^{commit}")
            if subprocess.run(["git", "-C", str(ROOT), "merge-base", "--is-ancestor",
                               preview_commit, commit], check=False).returncode != 0:
                raise ValueError("Development preview version already reserved by another commit")
    if tagged_commit or preview_commit:
        changed = git("diff", "--name-only", tagged_commit or preview_commit, commit, "--", *CORE)
        if changed:
            raise ValueError(f"Core release inputs changed under existing version {core}: {changed}")
    return {
        "commit": commit,
        "core_version": core,
        "matching_release_tag": tag if tagged_commit else None,
        "matching_tag_commit": tagged_commit,
        "matching_development_preview_commit": preview_commit,
        "safari_lab_manifest_version": lab,
        "reachable_local_release_tags": releases,
        "scope": "Committed source and local tags only; not publication, installation or live acceptance.",
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ref", default="HEAD", help="Commit or ref to inspect")
    args = parser.parse_args()
    try:
        print(json.dumps(inspect(args.ref), indent=2))
    except (OSError, subprocess.CalledProcessError, ValueError) as exc:
        print(f"CANDIDATE_BASELINE_FAILED: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
