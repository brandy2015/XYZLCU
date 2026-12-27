# 1.2.0-dev.11 编辑按键、查看要求和复制文稿

2026-12-27 在 `main 61df530` 的工作区验证。独立应用位于 `build/CodexTasks-dev.11/XYZLCU Quick.app`。[入门](../AGENT_QUICKSTART.zh-CN.md) · [验证数据与构建摘要](CODEX_TASK_EDITING_20261227.json) · [参考资料](../CODEX_REUSE.zh-CN.md)

## 从实际缺口到复查

在本机创建独立样本应用，主菜单为空，面板是当前键盘窗口。在任务输入、暂停补充、正文依次合成 ⌘A。旧版直接调用按键入口均返回 false，通过应用发送事件也未选中文字。修复后三处两种入口均选中了整段。

| 自建输入 | 改前选中长度 | 改后选中长度 | 全长，UTF-16 |
| --- | ---: | ---: | ---: |
| 任务 | 0 | 10 | 10 |
| 暂停时的要求 | 0 | 4 | 4 |
| 正文 | 0 | 11 | 11 |

旧面板宽 430 点时，已提交要求框宽 260 点，不可选中。样本单行需约 2620 点。现改由[只读文字区](../../Integrations/AgentControlCenter/QuickActionView.swift)展示，进度刷新时保留选择和滚动位置。原生窗口测试把长要求滚到末尾，暂停后仍能看到末尾。下图为内部离屏绘制的模拟数据。

<img src="../assets/codex-edit-long-zh-hans.png" alt="执行中显示两行要求，正文显示已完成的议程" width="588" />

<img src="../assets/codex-edit-partial-zh-hans.png" alt="已保留第一项，版本菜单与右边的复制按钮分开" width="588" />

## 操作边界

- [快捷键](../../Integrations/AgentControlCenter/QuickActionTextEntry.swift)仅交给当前窗口的对应编辑器。选择或复制只读文字不解锁修改。输入法标记文字、重复按键和其他修饰键另行检查。在任务框使用编辑快捷键会解除本次收尾口令，取消已排队的提交。要求原有的单行、2048 字节限制不变，超长与含隐藏格式的提示分开显示。
- [整版复制](../../Integrations/AgentControlCenter/QuickActionController.swift)需预览可见、空闲，菜单选项与正在显示的正文都匹配。按钮会替换本机剪贴板，使用 currentHostOnly。绿色勾代表写入调用成功，不改变另存状态。准备新内容时旧内容就可能丢失，不能保证出错后旧值仍在。普通 ⌘C 沿用系统的复制行为。
- [独立样本](../../scripts/fixtures/QuickEditingKeyChecks.swift)使用私有板替换选区复制、剪切、粘贴。整版验证先检查真实按钮的接线、位置和点击命中，再向控制器传入私有板。没有点击会写入通用剪贴板的实际按钮。旧版本、正文不一致、收起和忙碌时拒绝获取粘贴板，切换版本或 1.5 秒后恢复图标。
- 最初的私有板探针单传字符串类型失败。另用挂入和未挂入窗口的文字区，对 A、🧩、测试做 30 组比较。只传字符串类型及手动声明后调用单类型写入在本机各 0/6。采用控件可写类型列表、直接写入字符串、准备仅本机内容后写入字符串，各 6/6 读回一致。改用可写类型列表验证选区。撤销样本将两次输入分到不同事件循环，另将含零宽连接符的表情作为拒绝样本，未放宽格式规则。

## 结果

| 项目 | 实测 |
| --- | --- |
| 运行环境 | Apple 芯片，macOS 27.3，SDK 27.3，Swift 6.4.4。菜单栏应用以 Swift 6 构建并将警告视为错误 |
| AppKit | 12 种语言自检通过。离屏 12 种语言、6 种状态、2 种宽度共 144 张。人工抽看中英文宽窄版。LaunchServices 单独启动的输入、合成、⌘D、⌘A、确认、菜单、重开通过。AX 与录屏状态均为 false |
| 流程 | 43 个场景共 80 个模拟请求。另跑编辑 4 个场景 4 次模拟请求、原文 6 个、暂停 2 个、部分稿保留、选文件取消和 20 秒到期。未调用真实 Codex，最近一次真实规划和两项生成见 [dev.10](CODEX_WRITING_PAUSE_20261227.md) |
| 退出 | 6 种情形通过。故意拖延的替身在 2514 毫秒时退出等待，仍有一处临时目录且未确认清理完成。没有推断子进程已终止 |
| 核心 | SwiftPM 525 项，失败 0。核心 126 项、传输 68 项及 MCP doctor 通过。隔离截图错误、慢截图 58 毫秒、识别超时 1 毫秒均符合预期。正常样本 3675 毫秒读到 HELLO VISION |
| 另有授权的宿主 | 自有双窗口 36 项通过，跳过 0。关闭管道后 36 毫秒返回且无迟到 OCR 结果。整窗截图 128 毫秒、识别 3491 毫秒。区域截图 131 毫秒、识别 55 毫秒。两者均匹配独立定位的按钮。一次样本包含预热差异 |
| 热连接 MCP | 每版 40 次交替定位。1.1.7 的 p50 / p90 为 9.000 / 15.474 毫秒，本版 8.128 / 13.760 毫秒。供诊断用 |
| 打包 | 解压后字节比对应用主程序、内置核心和 CLI / MCP 两个程序，arm64 与 x86_64 切片、ad-hoc 签名验证通过。没有安装、公证、正式归档或发布 |

最低目标 macOS 13。未在 Intel 机器或 macOS 13 系统上运行。未验证物理键鼠、麦克风、真实跨应用拖动、真实睡眠、用户切换和第三方窗口。没有更改辅助功能、录屏授权或控制模式。

## 复查

在此检查点的源码副本和新输出目录运行。图形部分需要 Mac 图形会话。离线测试不需要 Codex 账户。模拟应用只使用自己的临时窗口。

```sh
swift test
bash scripts/test-codex-flow.sh
bash scripts/test-codex-flow.sh --keys
bash scripts/test-codex-flow.sh --pause
bash scripts/test-codex-flow.sh --items
bash scripts/test-codex-flow.sh --entry
bash scripts/test-codex-flow.sh --picker
bash scripts/test-codex-flow.sh --expiry
bash scripts/test-codex-exit.sh
XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_quick_preview.sh
app="$PWD/build/CodexTasks-dev.11/XYZLCU Quick.app"
"$app/Contents/MacOS/XYZLCUAgent" --selftest
```

自有窗口样本要求已有授权。没有额外的 1.1.7 核心参数时不做成对性能比较。

```sh
XYZLCU_TEST_CODEX=0 python3 -B scripts/identity_integration_test.py "$app/Contents/Helpers/xyzlcu-core" --quick-actions
```
