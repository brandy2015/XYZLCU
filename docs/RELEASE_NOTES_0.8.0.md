# XYZLCU 0.8.0 release notes

This historical release introduced process identity diagnostics, strict request and proof schemas, protected-app policy checks and a disposable verification app. The public Releases page now carries 0.12.2. For installation and ordinary window control, see the [0.12.2 release notes](RELEASE_NOTES_0.12.2.md) and the [user guide](USER_GUIDE.md).

## Behavior in 0.8.0

- The executor compared the process start time, executable identity, signatures and architecture around each diagnostic read. It returned the request nonce and refused mismatched identities.
- Injectable-provider tests covered closed JSON parsing, the single-use execution ledger, revocation and publication of completed responses. Owner policy files were checked for ownership, mode, path continuity and unsafe file links.
- The window catalog returned bounded metadata and explicit thumbnail unavailability. Stronger identity requirements kept production capture, Accessibility content and actions, and background app launch unavailable through the structured interface.
- In **0.8.0**, the ordinary input, activation, capture and permission-request routes also refused dispatch, including through aliases, MCP and batch execution. Display capture prewarming was disabled in that release.

## Verification

The run recorded 62 XCTest cases, 239 CLI/client/MCP assertions and a background fixture result of **21 passed, 5 skipped, 0 failed**. Four skipped cases required missing providers. The fifth detected pointer movement between two passive observations. No new system grants were requested.

The release ZIP contained universal arm64 and x86_64 client and core binaries with ad-hoc signatures and SHA-256 checksums. Runtime tests covered the native Apple Silicon slice. Intel received build and signature checks. [Detailed 0.8.0 verification](IDENTITY_PROOF_VERIFICATION.md)

## 中文

0.8.0 引入了进程身份诊断，同时暂停了普通控制路径。这是该历史版本的行为。公开下载现提供 0.12.2。当前版本的窗口专注、后台输入、截图和按需授权方法见[中文操作指南](USER_GUIDE.zh-CN.md)。
