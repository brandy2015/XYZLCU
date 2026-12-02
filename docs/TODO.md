# XYZLCU 后台控制验证清单

本页面向复现问题的用户和维护者。想完成安装、授权或第一次后台编辑，请先看[中文操作指南](USER_GUIDE.zh-CN.md)。下表给出 0.12.2 可重跑的检查，后面列出仍待验证的场景。[版本更新](../CHANGELOG.md)

## 已有回归检查

这些脚本随源码提供。请在安装了 macOS 开发工具和 Python 3 的 Mac 上，从源码根目录运行 `./build.sh`。第一项可以单独运行；后四项需要已登录的图形会话，脚本会创建专用测试窗口。

| 要检查的行为 | 执行方式 |
| --- | --- |
| 输入路由、锁定策略、CLI 和 MCP 参数 | `./scripts/selftest.sh` |
| 后台写入指定窗口、切换目标、跑边启动失败时保留绑定 | `python3 -B scripts/identity_integration_test.py build/xyzlcu-core --focus` |
| 读取期间切换窗口时识别已经过期的控件引用 | `python3 -B scripts/identity_integration_test.py build/xyzlcu-core --focus-reads` |
| 按应用或进程筛选窗口，在已有授权下截图或操作控件 | `python3 -B scripts/identity_integration_test.py build/xyzlcu-core --lock-capture` |
| 截图导出失败后重试，比较上一次成功的画面 | `python3 -B scripts/identity_integration_test.py build/xyzlcu-core --diff-retry` |

只检查授权时，请使用遇到问题的入口。在终端运行 `xyzlcu check --permission accessibility`（读写控件）或 `xyzlcu check --permission screen-recording`（截图）。MCP 客户端可调用 `check`，传入 `{"permission":"accessibility"}` 或 `{"permission":"screen-recording"}`。这些命令只读取当前授权状态。

图形测试结束会打印通过、跳过、失败的数量及本机报告位置。若看到 `SKIP`，请记录跳过原因。若看到 `FAIL`，请提供失败的检查名、预期和实际结果，以及 macOS 版本和调用入口。报告可能包含本机路径和进程信息，提交问题时只摘录已去除个人信息的相关行。[问题模板](../.github/ISSUE_TEMPLATE/bug_report.md)

## 待覆盖的兼容性场景

- 在不同系统版本上验证窗口遮挡、移出屏幕、最小化、切换桌面和恢复后的行为。分别记录旧版单帧捕获和新版截图接口的结果。
- 在原生、WebKit 和 Chromium 控件上复查单击、双击、按键提交、滚动和文本选区。记录实际控件值，区分已派发操作和已验证结果。
- 在两个同进程窗口上复查延迟操作。目标关闭、替换或失去关联时，应记录拒绝结果及另一窗口的状态。
- 验证处于休眠或节能状态的后台应用，以及耗时控件响应遇到用户切换前台的情形。前后两次指针或前台快照只能证明各自采样时的状态。
- 为更多 MCP 客户端整理接入示例，分别说明启动方式、会话重连和 macOS 授权归属。使用临时文稿和示例配置。
