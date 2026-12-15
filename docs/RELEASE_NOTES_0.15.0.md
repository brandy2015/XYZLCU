# XYZLCU 0.15.0 — Development preview / 开发预发行

**Opt-in preview, not stable.** The owner requested the numeric version 0.15.0. The version number does not imply that production Agent acceptance is complete. Recommended stable remains 0.14.1; existing 0.14.3 installations need not be replaced.

## Scope / 范围

- Core capture permission: remove the positive 30-second cache, fresh passive preflight checks, terminal request refusal on observed revocation, invalidate retained frames/content/diff state.
- Independent Agent IPC groundwork: bounded diagnostic-only admission, frame transport, exact-byte request digest and once-only local receipt consumption. Tested with independent disposable child processes and synthetic endpoint identity. These are groundwork modules, not a production Agent connection.
- Preserve the existing C Client/Swift Core routing, existing permissions, minimum macOS 13 target and independent Safari Lab 0.1.10.

The ZIP contains only CLI/Core, paired installer, license, notes and manifest. It does not install the independent Agent, test fixture or Safari extension. It does not grant any macOS permission.

## Install / 安装

Use an isolated QA prefix first; do not interrupt existing tasks. Verify checksum before extracting.

    shasum -a 256 -c SHA256SUMS
    unzip xyzlcu-v0.15.0-macos-universal.zip
    cd xyzlcu-v0.15.0-macos-universal
    python3 install_pair.py --from-build . --bin-dir "$HOME/Developer/XYZLCU-0.15.0-QA/bin"
    "$HOME/Developer/XYZLCU-0.15.0-QA/bin/xyzlcu" --client-version
    "$HOME/Developer/XYZLCU-0.15.0-QA/bin/xyzlcu" --version

Both versions must report 0.15.0. The isolated prefix is not a production MCP registration. Use only disposable owned fixtures and separate test sessions. Do not mix running old and new production writers; normal paired installation/rollback requires an idle compatible state and the existing installer guards. Never discard scheduler checkpoints to force rollback.

## Open gates / 已知限制

Real independent Agent authorization and TCC attribution, live macOS audit/signing identity and GUI-session authentication, production IPC routing and response publication, actual revocation, visible Agent UI, historical native AX multiline and Safari hidden-tab transaction, ColumnView, launchd AX and extended workload remain open. The archive is locally ad-hoc signed, not notarized; Intel and minimum OS execution require independent testing. No stable promotion or production GUI acceptance is claimed.

See [A05](validation/CORE_CAPTURE_PERMISSION_A05_20261214.md), [A06](validation/AGENT_IPC_RECEIPT_A06_20261215.md), and [handoff](../codex.md). Release-specific validation is recorded separately after running the actual release binary.
