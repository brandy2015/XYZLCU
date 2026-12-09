# XYZLCU 0.14.3 — Integrated distribution / 整合发行版

Opt-in pre-release. This owner-requested version is rebuilt from the unified RC9 core with matching C and Swift version 0.14.3. No new runtime functionality or Safari fix is claimed. Recommended stable remains 0.14.1.

## Changes / 更新

- Retains unified UI, exact AX readback, scoped press diagnostics and scheduler improvements from RC9.
- Core/client version constants and version-sensitive test expectations synchronized.
- Actual validation: 192 XCTest, 110 selftest, 68 protocol assertions, 25 transport checks, installer regression, arm64/x86_64 build and strict ad-hoc signatures.
- Independent Safari Lab 0.1.10/native 1.1.10 remains unsigned and is not in the CLI package.

## Install / 安装

Download ZIP and SHA256SUMS from the same release. Finish active tasks and normally disconnect idle MCP clients and stop idle services before installing. Stop on checksum failure.

    shasum -a 256 -c SHA256SUMS
    unzip xyzlcu-v0.14.3-macos-universal.zip
    cd xyzlcu-v0.14.3-macos-universal
    python3 install_pair.py --from-build .
    export PATH="$HOME/.local/bin:$PATH"
    xyzlcu --client-version
    xyzlcu --version
    xyzlcu doctor --mcp

Both versions must report 0.14.3. Rollback requires a complete prior pair and compatible scheduler metadata. Do not discard checkpoints to force a downgrade.

## Known limitations / 已知限制

macOS 13+ deployment target; Apple silicon build and execution checked, Intel runtime and minimum OS runtime not verified. Ad-hoc signed, not notarized. Both native Safari multiline paths failed under RC9 and remain open; no change to either implementation. Lab real Safari lifecycle, hidden-tab receipts, independent readback, production editor/save compatibility, ColumnView, launchd AX and extended mixed workload are not fully accepted.

0.14.3 is not a stable promotion. No production webpage access, expanded permissions or installed upgrade is claimed.

[Actual build and distribution evidence](validation/RELEASE_0.14.3.md) · [RC9 historical evidence](validation/UNIFIED_RC9_20261209.md) · [Codex handoff](../codex.md).
