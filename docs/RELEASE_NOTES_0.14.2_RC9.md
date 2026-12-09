# XYZLCU 0.14.2-rc.9 — Unified pre-release / 四机整合预发行版

macOS 13+, universal arm64/x86_64. Opt-in pre-release, not the recommended stable 0.14.1. This CLI ZIP contains the verified paired core/client, installer, license, manifest and notes; the independent Safari Lab is source-only in this release.

- RC8 redesigned nonactivating focus outline, motion/contrast adaptation and the Safari UI checkpoint.
- M4 exact UTF-16 stable readback and no-op protection; distinguish AX owner/action/enabled capability and refuse unsupported scoped input.
- M4's bounded explicit Lab binding, metadata-only IndexedDB receipt journal, native request contract and optional disabled-by-default native receipt mirror; M6-1's monotonic single-dispatch deadlines and sanitized diagnostics. Lab 0.1.10/native 1.1.10, unsigned separately built; not in CLI ZIP.
- 192 XCTest, universal signed pair, 110 selftest, 68 structured assertions, 25 transport checks, 8 native text, 9 press capability, 8 bounded press, 9 deep-search, 38 scheduler, isolated installation and rollback regression passed. Focus 18 pass/1 skip/0 fail. Lab 74 UI, 48 routing, 9 binding, 9 journal, 43 contract, 18 mirror, 4 config, 15 journal WebKit, 34 DOM, 8 state and 20 deadline checks passed. See [exact integrated validation](validation/UNIFIED_RC9_20261209.md).

## Install

Stop active XYZLCU tasks, daemons and MCP sessions normally before installing; do not replace active writers. Download ZIP and SHA256SUMS from the same pre-release:

    shasum -a 256 -c SHA256SUMS
    unzip xyzlcu-v0.14.2-rc.9-macos-universal.zip
    cd xyzlcu-v0.14.2-rc.9-macos-universal
    python3 install_pair.py --from-build .
    export PATH="$HOME/.local/bin:$PATH"
    xyzlcu --client-version
    xyzlcu --version

Both versions must report 0.14.2-rc.9. Use paired installer rollback only when compatible with stored scheduler metadata; keep backup. Ad-hoc signed, not notarized; Intel hardware not tested. No permission grant is part of installation.

## Known limits / 已知限制

原生 AXValue/AXSelectedText 多行写入仍未通过；0.1.10 Safari Lab 未完成真实 Safari 回执、隐藏页读回和生产网页验收。新版 AXPress 诊断更加严格，未知启用状态或未提供 AXPress 时拒绝操作，不回退全局输入。ColumnView、完整 launchd AX、长时间混合负载等正式门禁仍开放。正式稳定版保持 0.14.1，不自动升级已安装工具。
