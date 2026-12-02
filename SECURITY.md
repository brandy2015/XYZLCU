# Security policy

The latest release receives security fixes. Check the version you ran with `xyzlcu --version` and compare it with the latest entry in the repository’s **Releases** tab. 安全问题的[中文报告步骤](#中文报告步骤)见下文。

## Reporting a vulnerability

1. Sign in to GitHub, open this repository’s **Security** or **Security and quality** tab, and select **Report a vulnerability**. The repository has private vulnerability reporting enabled. If you cannot see the form, open a blank issue asking for a private contact and save the details for that conversation. [GitHub’s reporting instructions](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/report-privately)
2. Give the XYZLCU version, macOS version and calling client. Describe what should have been protected, which action you took, and the observed effect. For example, distinguish an input reaching a second document from the selected application bringing itself to the front.
3. Use blank test windows labelled A and B. Include only the relevant error or result fields. Raw diagnostics, screenshots, permission reports and MCP settings can contain account paths, document contents or credentials.

For an installation issue or repeated permission prompts without unexpected access, the ordinary bug template accepts a redacted description. [Contribution guide](CONTRIBUTING.md)

## What the window controls enforce

Focus mode binds ordinary commands to a selected process and window. It checks the process and window again and refuses routes that require global input or foreground activation. Ordinary strict locks and foreground checks also limit where commands can act. macOS or the target application can still change state between a check and the action. A target application can activate itself, and a before-and-after pointer check can miss movement between samples. [Window controls](docs/USER_GUIDE.md)

Accessibility and Screen Recording are granted by macOS to the responsible launching context. A scoped `check --permission` reads the current status. In a focused or locked session, missing-permission guidance identifies the host and its System Settings pane. Recheck through the original client after a grant. A different launching host or a newly signed binary can receive a different decision. After installing an update, reconnect existing MCP sessions to load the new executable.

## Structured diagnostics and capture

Process observations report identity metadata. Ordinary focus, lock, input and screenshot commands use their own controls. The explicit practical capture interface applies additional process, window and protected-app checks to one selected window. Endpoint observations cannot prove continuous identity if a window is replaced with indistinguishable metadata, or classify all sensitive content within a window. Authenticated consumer admission remains unavailable. Protocol 2 does not transport proof or key file descriptors. Local ad-hoc signing supplies no independent publisher identity. [Practical capture contract](docs/IDENTITY_PROOF_PRACTICAL.md)

The 0.8.0 design, review and verification describe the historical structured protocol. In particular, the report’s all-entry-point refusals apply to that release. [Design](docs/IDENTITY_PROOF_DESIGN.md) · [Review](docs/IDENTITY_PROOF_REVIEW.md) · [Verification](docs/IDENTITY_PROOF_VERIFICATION.md)

## 中文报告步骤

1. 发现输入串窗、意外截图或隐私泄露时，请登录 GitHub，进入本仓库的 **Security / Security and quality → Report a vulnerability** 提交私密报告。如果入口不可见，公开 Issue 中只需询问私下联系方式。
2. 提供 XYZLCU 版本、macOS 版本和出错的客户端。用两份空白文稿描述选择了哪个窗口、期望发生什么、实际影响了哪里。如需附图，仅保留测试窗口，并遮盖文件名和账号信息。
3. 只有重复授权或安装失败时，可在普通问题模板中填写错误码、权限名和授权状态。[中文提报步骤](CONTRIBUTING.md#中文提报步骤)
