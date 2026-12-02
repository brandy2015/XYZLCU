# Security policy

The latest release receives security fixes. Use the repository’s **Releases** tab to identify the published version.

## Reporting a vulnerability

Use **Security → Report a vulnerability** in the GitHub repository when that option is available. If you cannot find it, open an issue asking for a private reporting channel and keep the technical details private. In the private report, include the affected version, the expected boundary, a minimal reproduction using disposable data, and the observed effect.

## What the window controls enforce

Focus mode binds ordinary commands to a selected process and window. It checks the process and window again and refuses routes that require global input or foreground activation. Ordinary strict locks and foreground checks also limit where commands can act. macOS or the target application can still change state between a check and the action. A target application can activate itself, and a before-and-after pointer check can miss movement between samples. [Window controls](README.md)

Accessibility and Screen Recording are granted by macOS to the responsible launching context. A scoped `check --permission` reads the current status. In a focused or locked session, missing-permission guidance identifies the host and its System Settings pane. Recheck through the original client after a grant. A different launching host or a newly signed binary can receive a different decision. After installing an update, reconnect existing MCP sessions to load the new executable.

## Structured diagnostics and capture

Process observations report identity metadata. Ordinary focus, lock, input and screenshot commands use their own controls. The explicit practical capture interface applies additional process, window and protected-app checks to one selected window. Endpoint observations cannot prove continuous identity if a window is replaced with indistinguishable metadata, or classify all sensitive content within a window. Authenticated consumer admission remains unavailable. Protocol 2 does not transport proof or key file descriptors. Local ad-hoc signing supplies no independent publisher identity. [Practical capture contract](docs/IDENTITY_PROOF_PRACTICAL.md)

The 0.8.0 design, review and verification describe the historical structured protocol. In particular, the report’s all-entry-point refusals apply to that release. [Design](docs/IDENTITY_PROOF_DESIGN.md) · [Review](docs/IDENTITY_PROOF_REVIEW.md) · [Verification](docs/IDENTITY_PROOF_VERIFICATION.md)

## 中文

发现目标串窗、意外输入、未经预期的截图或权限问题时，可用临时文稿复现并记录版本、调用方式和影响。涉及安全漏洞，请通过仓库 **Security → Report a vulnerability** 私下报告。若入口不可用，可在 Issues 里仅询问私密渠道。
