# main 合并验证 · 2026-12-29

开发版 `2.0.0-dev.2026122901`，构建号 50，未发布。原始基线为 `5069c01`，功能分支已有 19 个提交，截至 `4911372`。两边的未提交改动分别保存为 `6c75c10` 和 `4bcaf1b`。合并保留了两条历史和原有发布标签。

## 合并边界

- [RC5](SAFARI_WEB_RC5_20261229.md) 的等待正文、标题核对、接管及权限诊断与[功能分支](PEER_UPDATES_20261229.md)的受保护编号、增量观察、菜单与服务队列共同保留。网页等待需要完整的文本，不能与 delta、wait_change_ms 或 controls_only 混用。网页内容计入普通快照。检查操作回执和实际业务结果，超时不重放。
- 一次性 OCR 只支持显式直连、无绑定、明确指定 PID 和窗口、private 与 join_lines 同时为真。工作进程启动前统一规范化可执行路径并精确比较，保留父进程身份、窗口归属、权限和互斥检查。
- 调试期间首次识别因临时路径别名失败。修复之后，Debug 和 Release 的准确识别各有一次未在测试客户端的 20 秒内返回。测试仅对该项按 CLI 的 135 秒接收窗口读取最终回执，核心的 120 秒上限不变。独立 Release 窗口复测准确识别耗时约 4.2 秒。未证明前两次超时的具体原因，也不保证固定延时。

## 本机结果

在独立目录运行，arm64 macOS，未安装开发版。没有通过测试更改系统权限或操作个人网页。

| 检查 | 结果 |
| --- | --- |
| swift test 和 swift test -c release | 各 739 项通过 |
| App Swift 6 类型检查 | arm64，部署目标 macOS 13，通过 |
| scripts/verify_bundle_version_test.py | 9 项通过 |
| scripts/selftest.sh | 164 项自检、68 项身份与传输断言、MCP doctor 通过 |
| scripts/mcp_read_contract_test.py | 10 个隔离连接，168 条响应通过 |
| scripts/transport_deadline_test.py | 传输、队列、移动回执、版本不匹配和超时检查通过 |
| --web-read 和 --observation | 分别通过 11 和 45 项 |
| --focus | 21 项通过，桌面外部切换期间的指针与前台比较跳过 |
| --ocr-lines-one-shot | 24 项通过。Vision 直接返回完整短语，分词框组合验证跳过 |

窗口用例通过 `python3 -B scripts/identity_integration_test.py /absolute/path/to/xyzlcu-core --web-read` 运行，其他套件单独替换最后一个参数。仅使用自有测试窗口和隔离的用户、缓存及套接字目录。没有执行合并版双架构归档、公证、Intel 实机、旧系统或真实 App Store Connect 业务写入验证。
