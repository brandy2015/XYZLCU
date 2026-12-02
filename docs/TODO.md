# XYZLCU 后台控制验证清单

这份清单源于 0.7.1 的后台输入、Electron 控件及 MCP 授权问题。下表给出 0.12.2 可重跑的检查入口，后面列出仍值得验证的场景。历史实测中的个人文稿、宿主配置和本机路径已省略。[当前使用说明](../README.zh-CN.md) · [版本更新](../CHANGELOG.md)

## 已有回归检查

先在仓库根目录执行 `./build.sh`。使用图形会话的检查会建立专用测试窗口。

| 要检查的行为 | 执行方式 |
| --- | --- |
| 输入路由、锁定策略、CLI 和 MCP 参数 | `./scripts/selftest.sh` |
| 后台写入指定窗口、切换目标、跑边启动失败时保留绑定 | `python3 -B scripts/identity_integration_test.py build/xyzlcu-core --focus` |
| 读取期间切换窗口时识别已经过期的控件引用 | `python3 -B scripts/identity_integration_test.py build/xyzlcu-core --focus-reads` |
| 按应用或进程筛选窗口，在已有授权下截图或操作控件 | `python3 -B scripts/identity_integration_test.py build/xyzlcu-core --lock-capture` |
| 截图导出失败后重试，比较上一次成功的画面 | `python3 -B scripts/identity_integration_test.py build/xyzlcu-core --diff-retry` |

只检查当前宿主的一项授权时，从遇到问题的入口运行 `check --permission accessibility` 或 `check --permission screen-recording`。若需报告差异，注明 CLI 或 MCP、权限类别和检查结果即可。某一宿主已获授权，其他调用路径仍需独立验证。

## 待覆盖的兼容性场景

- 在不同系统版本上验证窗口遮挡、移出屏幕、最小化、切换桌面和恢复后的行为。分别记录旧版单帧捕获和新版截图接口的结果。
- 在原生、WebKit 和 Chromium 控件上复查单击、双击、按键提交、滚动和文本选区。记录实际控件值，区分已派发操作和已验证结果。
- 在两个同进程窗口上复查延迟操作。目标关闭、替换或失去关联时，应记录拒绝结果及另一窗口的状态。
- 验证处于休眠或节能状态的后台应用，以及耗时控件响应遇到用户切换前台的情形。前后两次指针或前台快照只能证明各自采样时的状态。
- 为更多 MCP 客户端整理接入示例，分别说明启动方式、会话重连和 macOS 授权归属。使用临时文稿和示例配置。
