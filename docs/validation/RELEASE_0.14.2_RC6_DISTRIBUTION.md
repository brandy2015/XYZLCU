# XYZLCU 0.14.2-rc.6 distribution verification — 2026-12-09

The source candidate accepted at d60faa48b84a6c496349414b9abfebe1b1d3b8b8 was published as an opt-in [GitHub pre-release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.6) at 2026-12-09T06:02:34Z (15:02:34 JST). The tag resolves to that exact source commit. Stable 0.14.1 remains the recommended general-use release. This follow-up does not replace or retag RC6, modify the released runtime sources, or publish another version.

## Published artifact

- ZIP: xyzlcu-v0.14.2-rc.6-macos-universal.zip; 2,213,770 bytes.
- SHA-256: 4c9f97264402d6771a5a9902dc9b5c04914e004f30b5014dddf342598b2eb342.
- Both the ZIP and SHA256SUMS were downloaded again and their actual bytes matched the size and SHA-256 metadata returned by GitHub.
- Archive layout and per-file hashes match BUILD_MANIFEST.json; the packaged installer and license exactly match the tagged source files. Both executable files contain arm64 and x86_64 and pass strict signature verification with the expected signing identifiers.
- Minimum macOS 13 is the declared release baseline. This is ad-hoc signature verification, not publisher trust, Developer ID signing, notarization, Intel hardware testing, or a reproducible-binary proof.

## New acceptance on M6-2

| Check | Result |
| --- | --- |
| Downloaded artifact and external SHA-256 | Passed |
| ZIP layout, regular file modes, manifest and per-file digests | Passed |
| Universal slices, signature validity and identifiers | Passed |
| Archive verifier negative cases | 10/10 rejected |
| Existing paired installer regression | Passed using a temporary prefix and signed disposable fixtures |
| Real downloaded RC6 pair in isolated installer/MCP-path test | Passed |

Negative cases: unexpected path, duplicate ZIP entry, missing installer, altered binary with recomputed outer checksum, wrong source revision, wrong external checksum, symlink entry, missing executable bit, duplicate manifest key, and altered installer with recomputed manifest. The verifier inspects expected regular files only and never executes the downloaded payload during archive verification. Its installer regression is a separate test: existing signed fixtures exercise migration, interruption recovery, concurrent installs, rollback, unsigned/mismatched rejection, stable MCP paths, scheduler leases and checkpoint downgrade refusal. The real RC6 pair is used in an isolated temporary install/MCP-path test; this is not a live upgrade of an installed tool or a real application permission migration test.

Source acceptance (177 XCTest, both ListView checks 15/15, 110 core checks, 68 structured assertions, 25 transport checks) is recorded in [the original RC6 acceptance report](RELEASE_0.14.2_RC6.md), not rerun by this distribution review. Native ColumnView and explicit item-open coverage, Safari multiline editing, live Safari transport, real launchd AX, longer workloads, Intel runtime and notarization remain open. Safari Lab is independent and not included in the CLI ZIP.

## Repeatable verification

From a full checkout, after obtaining the release tag, ZIP and SHA256SUMS from the intended GitHub release:

    python3 -B scripts/verify_release_archive.py --archive /path/to/xyzlcu-v0.14.2-rc.6-macos-universal.zip --checksums /path/to/SHA256SUMS --version 0.14.2-rc.6 --commit d60faa48b84a6c496349414b9abfebe1b1d3b8b8

Run scripts/verify_release_archive_test.py with positional ZIP, checksum path, version and full source commit to repeat the malformed-archive checks. The helper accepts this manifest-bearing archive format; older release layouts may not match. Independently obtain the trusted release metadata; self-consistent ZIP/manifest/checksum data alone cannot establish publisher authenticity.

Local evidence: /tmp/XYZLCU-RC6-release-review.ZVG9r3 on M6-2 (temporary directory), including release.json, archive-verification-final.json, archive-tests-final.log and installer-tests.log. No installed executable, scheduler state, browser permissions or existing release artifact was changed.
