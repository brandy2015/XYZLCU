# Contributing to XYZLCU

XYZLCU welcomes bug reports, compatibility reports and pull requests. Security issues have a private reporting channel. [Security policy](SECURITY.md)

## Reporting a bug

Open the repository’s Issues tab and choose **Bug report**. Reproduce the problem on a disposable document. Include the XYZLCU version, the macOS major version, whether the command ran through the CLI or MCP, and the shortest steps that show the problem. Quote the relevant error code or message. Replace document titles, text fields and file paths with example values.

For permission problems, run the scoped check through the same client that failed. A report can say “the accessibility check returned false through MCP.” Raw `whoami` and `check` output can include the launching application, account paths and process identifiers. Share only the fields needed to explain the result.

## Reporting host compatibility

Specify how you connected the client, which operation you tried and what the target window did. For example, a background-edit report can record whether the chosen field changed, whether a second document stayed unchanged and whether the target came to the foreground. Use the version of the host application when it affects reproducibility.

## Preparing a pull request

1. Create a branch from `main`. Keep the runtime dependency-free and local to macOS.
2. Build with `./build.sh` using the Swift toolchain from Xcode or Command Line Tools. Run `swift test` and `./scripts/selftest.sh`.
3. For changes to background window selection or input, run `python3 -B scripts/identity_integration_test.py build/xyzlcu-core --focus` in a graphical session. The test creates disposable windows. Report skipped checks and their reasons.
4. Describe the user-visible change and the test results. Update both language editions of the README when commands or behavior change. [English README](README.md) · [中文说明](README.zh-CN.md)

Features for bypassing bot detection, solving captchas or disguising automation as human input fall outside the project’s scope. Contributions use the project’s [MIT License](LICENSE).

## 中文

请用临时文稿复现问题，说明 XYZLCU 版本、macOS 主版本、命令行或 MCP 调用方式、预期结果和实际结果。权限问题请在出错的客户端里使用 `check --permission` 检查对应权限。公开报告可提供错误码和授权状态，请先移除用户名、绝对路径、窗口标题及实际文稿内容。涉及漏洞时请使用私密渠道。[安全说明](SECURITY.md)
