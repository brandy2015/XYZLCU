# 从菜单找回正在运行的进度小窗

本机预览 `1.2.0-dev.32`，基线 `main 61df530`。[实测数据与构建摘要](CODEX_RESTORE_PROGRESS_20261227.json) · [GitHub 与 AppKit 参考](../CODEX_REUSE.zh-CN.md)

## 在这台 Mac 上试

从空白练习区打开菜单栏的 **这次说一句，显示进度小窗**。用系统听写或键盘输入“请先清零，再帮我加三次，开始执行”。看到小窗后趁任务还在运行，拖动它再点 ×。打开 Quick 菜单，选 **显示悬浮进度**。如果显示器和可用范围保持一致，新小窗会回到之前的位置。直接把正在执行的主面板收起，也可以这样打开进度。

- 看全文、核对计划或打开已完成的回执，请点菜单中的任务摘要。
- 点小窗红色按钮或菜单的 **停止当前任务** 会阻止后续步骤。已经执行或派发的步骤不能撤回。结果不明时请检查目标。
- 任务结束、面板已经显示、显示器变化或工作区中断时，找回选项可能不出现。恢复进度不会确认外部计划、重新请求 Codex 或延长批准期限。

## Restore a live strip

Hide an active floating strip with × or collapse the task panel. In Quick, choose **Show floating progress** to reopen only the strip. The summary opens the full panel. A hidden review still expires at its original deadline. A stop can prevent later actions and cannot undo an earlier dispatch.

## 问题与修复

[dev.31 的对照样本](CODEX_EXCERPT_MERGE_20261227.json)使用真实的 AppKit 动作分发，向本机测试控制器传入已经移出菜单的摘要、以及仍带原标识的暂停副本。前者会展开新任务，后者会请求暂停。这是构造的回调场景，未在用户的日常操作中观察到误触。

| 测试输入 | 改动前 | 改动后 |
| --- | --- | --- |
| 上个任务的摘要 | 显示新任务面板 | 新任务仍隐藏 |
| 复制的暂停项 | 当前暂停入口消失 | 仍能从原入口暂停 |
| 已移除、复制或上次隐藏的恢复项 | 旧版无此操作 | 原任务不变，小窗不显示 |
| 当前恢复项 | 旧版无此操作 | 只恢复一次，过期的停止按钮不能操作新小窗 |

[菜单控制器](../../Integrations/AgentControlCenter/ControlCenter.swift)校验当前菜单、控件本身、对应动作、可用性和任务身份，任务切换及回执产生时替换入口。[Quick 面板](../../Integrations/AgentControlCenter/QuickActionController.swift)为每次隐藏保留独立标识、窗口位置和屏幕信息。必须是同一运行中任务、同一屏幕及可见范围，且主面板和小窗都不在场。仅显式操作才恢复。打开详情、工作区中断或任务结束会撤销旧入口。菜单操作不依赖新的后台服务。

## 实测

- Apple Silicon、macOS 27.3、Swift 6.4.4。Quick、CLI 和核心为目标 macOS 13 的 arm64 与 x86_64 双架构临时签名构建。应用包与命令行包均在本机解包核对。Swift 584 项、核心离线 126 项、68 项协议与消费端检查、MCP doctor 和独立 Vision 样本通过。截图延迟与识别预算分别触发拒绝，正常样本识别出 HELLO VISION。
- [退出与菜单测试](../../scripts/fixtures/QuickActionQuitFixture.swift)通过六项退出、旧停止项及上述菜单回调检查。强制超出清理等待预算的规划器样本仍报未确认清理。离线 30 组含 43 个基础场景、90 秒口令及 20 秒跟进的实际计时检查。12 种语言、两种宽度自检通过。
- [已授权宿主的临时双窗口](../../scripts/fixtures/QuickActionPanelFixture.swift)使用模拟规划器和真实 AX，通过 52 项，零跳过。恢复待确认计划后计数保持 4，仅有原来的一次请求，原时限到达后旧恢复标识无效。另一次通过完整面板批准后，小窗恢复保留原任务和预览时长，停止后保留 1/3 及已派发状态，未重试。对自有窗口的截图整图及区域 OCR 匹配到独立定位的按钮。
- [已登录 Codex 的内置练习](../../Integrations/AgentControlCenter/QuickActionLiveChecks.swift)只请求一次四步计划，13 项检查通过。程序输入，采用较长预览。移动、收起、找回后位置相同，前台应用未变。第 3 步预览中按菜单停止，保留 2/4 与计数 1。此前按钮和副本没有停止当前任务，展开后保留回执。
- LaunchServices 的独立 Quick 预览报告 AX 与录屏均为 false。启动和本次 Codex 自检均未输出 TSM 错误。没有验证实体切屏、键鼠、听写、真实睡眠、系统全局快捷键、用户窗口或生产数据。没有变更 TCC、控制模式或登录启动。没有安装、提交、发布、正式归档、公证、Intel 硬件或 macOS 13 运行验证。

## 复现

```sh
swift test
bash scripts/test-codex-exit.sh
bash scripts/test-codex-flow.sh --all
```

独立运行内置练习需要已经登录的 Codex。可选命令会发送一次固定练习，可能消耗用量。若已打开旧版，请先保存自己的文稿并从菜单退出。

```sh
open -n -g -W --env XYZLCU_DAEMON=0 --env XYZLCU_AUTOSTART=0 "build/CodexTasks-dev.32/XYZLCU Quick.app" --args --selftest-codex-menu-stop
```

已有授权的测试宿主可另用 `python3 scripts/identity_integration_test.py build/xyzlcu-core --quick-actions` 运行双窗口测试。保留授权缺失、跳过与失败记录，不能把测试宿主的权限计作独立 Quick 的权限。
