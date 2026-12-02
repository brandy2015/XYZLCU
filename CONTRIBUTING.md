# Contributing to XYZLCU

Use the repository’s **Issues → New issue** for bugs, compatibility reports and feature requests. To report an unintended disclosure or an operation reaching the wrong window, use the private channel. [Security policy](SECURITY.md)

安装和首次操作请见[中文使用指南](docs/USER_GUIDE.zh-CN.md)。用中文或英文都可以提交反馈，本文末尾有[中文提报步骤](#中文提报步骤)。

## Reporting a bug

Choose **Bug report** and reproduce the problem with a blank document. Include the output of `xyzlcu --version`, the macOS major version, the calling client (terminal or MCP), and whether you started a daemon separately. List the shortest steps that show the problem, your expected result, and the relevant error code or message.

For permission problems, run the scoped check from the client that failed. For example, run `xyzlcu check --permission accessibility` in the terminal, or call the MCP tool `check` with `{"permission":"accessibility"}`. For screenshots use `screen-recording`. The permission name and its true/false result are usually enough. Raw `whoami` and `check` output can include account paths and process identifiers.

## Reporting host compatibility

For a background-edit report, use two blank documents called A and B. State which one you selected, which one was frontmost, which app and version supplied the controls, and whether the chosen field changed. Replace window titles, real document text, screenshots and local paths with example values. For a feature request, choose **Feature request** and describe the task, today's result and an observable result that would meet your need. [Feature request template](.github/ISSUE_TEMPLATE/feature_request.md)

## Preparing a pull request

Create a branch from the current `main`. For runtime changes, use macOS with Xcode or Command Line Tools and Python 3. From the source checkout, run the following commands. The build produces a client and core under `build/`. These checks can run without granting Accessibility or Screen Recording.

```sh
./build.sh
swift test
./scripts/selftest.sh
```

If you change window selection or background input, also run the focus test in a logged-in graphical session. It creates two disposable test windows. For changes to locked screenshots, run the capture test in the same way.

| Change | Command after building |
| --- | --- |
| Window selection or input | `python3 -B scripts/identity_integration_test.py build/xyzlcu-core --focus` |
| Locked window capture | `python3 -B scripts/identity_integration_test.py build/xyzlcu-core --lock-capture` |

Describe the change that users will see and list the checks you ran, including the reason for each skip. Use the [pull request template](.github/pull_request_template.md) to record the results. The integration report under `build/` contains local paths. Share the pass/skip/fail summary and a redacted explanation. When commands or behavior change, update the corresponding instructions in both languages. [English README](README.md) · [中文说明](README.zh-CN.md)

Keep the runtime local to macOS and free of third-party dependencies. Features for bypassing bot detection, solving captchas or disguising automation as human input fall outside the project’s scope. Contributions use the project’s MIT license. The community guidelines explain how to report conduct concerns. [MIT License](LICENSE) · [Code of conduct](CODE_OF_CONDUCT.md)

## 中文提报步骤

1. 在仓库的 **Issues → New issue** 中选 **Bug report** 或 **Feature request**。漏洞、意外泄露或操作串窗请先看[私密报告说明](SECURITY.md)。
2. 用空白测试文稿复现，写明 `xyzlcu --version` 的结果、macOS 主版本、调用方式、复现步骤、预期和实际结果。用 A、B 代替真实窗口标题。
3. 遇到重复授权时，从出错的客户端检查。例如在 MCP 的 `check` 工具传入 `{"permission":"accessibility"}`；在终端运行 `xyzlcu check --permission accessibility`。报告权限名、结果和弹窗出现在哪一步即可。
4. 提交代码时，列出实际运行的检查、失败或跳过的原因。文档改动可列出检查过的链接、命令或操作步骤。
