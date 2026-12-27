# 1.2.0-dev.12 唤起后直接说一句话

2026-12-27，本机工作区 `main 61df530`。独立应用位于 `build/CodexTasks-dev.12/XYZLCU Quick.app`。[中文入门](../AGENT_QUICKSTART.zh-CN.md) · [原始数据与摘要](CODEX_TASK_SUMMON_20261227.json) · [GitHub 参考](../CODEX_REUSE.zh-CN.md)

## 真正在本机运行的任务

从 macOS LaunchServices 打开打包的预览应用。在练习区打开菜单选项，再收起、用菜单里的快捷操作唤起。程序在自己的输入框里插入“请先清零，再帮我加三次”及当前界面的收尾口令。没有按回车或提交按钮。面板显示即将提交，提交后的要求中已去掉口令。收起后，菜单从规划进入 1/4、2/4、3/4、4/4，每个阶段都观察到停止入口。内置计数器最后为 3，菜单留下完成标记。打开任务摘要后清除了标记，保留结果，没有重新等待口令。

[本次真实 Codex 验证](../../Integrations/AgentControlCenter/QuickActionLiveChecks.swift)使用本机已登录 CLI 和一条固定练习指令。文字由测试程序插入，菜单和面板动作由 AppKit 调用。没有实际录音、触发系统听写、按实体键、注册全局快捷键或操作外部用户窗口。图为离屏绘制的中文样本。

<img src="../assets/codex-summon-zh-hans.png" alt="练习区的蓝色波形表明已开始等待一句要求，右侧显示剩余时间" width="588" />

## 防止误提交

[菜单](../../Integrations/AgentControlCenter/ControlCenter.swift)仅在独立预览中显示此选项，默认关闭，状态只在进程中保留。勾选本身不会打开窗口或发送内容。菜单中的快捷操作、用户另行启用的 ⌃⇧Space 唤起才会检查是否适合接收一句话。应用启动、被动重开、语言切换和任务回执不走这条路径。语言菜单在有输入时锁定，避免重建面板时丢失文字。

[控制器](../../Integrations/AgentControlCenter/QuickActionController.swift)在展示前后检查空白写作或练习、是否有未读结果、原文、文稿、标记文字、分步选择、跟进按钮、警告或在办任务，再核对键盘窗口与编辑器。应用只收到文本，不能区分听写和打字。使用固定收尾口令的输入稳定约 800 毫秒后才自动提交。输入更正、Esc、关闭本次选项、收起、失焦和休眠都有独立回归。手动 ⌘D 仍保留原来的单次入口。

在同一个隔离 AppKit 探针中，用合成回车抢在计时器前提交，并记录交给模拟规划器的请求。只统计已进入等待的字段。

| 输入 | 旧版请求数 | 本版请求数 | 本版结果 |
| --- | ---: | ---: | --- |
| 空白 | 1 | 0 | 保持空白，提示先给出要求 |
| 只有收尾口令 | 1 | 0 | 请补充要求 |
| 要求加一次收尾口令 | 1 | 1 | 提交去掉口令的要求，计时器不能重复提交 |
| 要求加两次口令 | 1 | 0 | 请修正口令 |
| 无口令的明确要求 | 1 | 1 | 仍可按回车直接提交 |

初次菜单复查失败，隔离的状态读回显示等待确已开启，旧秒数格式却把 90 秒显示成 0:90。修改分秒计算后，以真实时间经过 1:30、1:00、0:59 和 0:01，在约 90.036 秒观察到到期。随后输入带口令的完整要求，未发出请求。20 秒按钮跟进单独观察到 20.009 秒到期。

## 回归与边界

| 项目 | 本机结果 |
| --- | --- |
| 应用 | macOS 27.3、SDK 27.3、Swift 6.4.4，Apple 芯片。Swift 6 菜单应用警告视为错误。12 种语言自检、系统启动检查通过。离屏绘制 12 种语言 × 4 个状态 × 2 种宽度共 96 张，抽看中、英、阿拉伯语。独立启动时 AX 和录屏状态均为 false |
| 隔离流程 | [8 个唤起场景](../../scripts/fixtures/QuickSummonChecks.swift)，共 5 次模拟请求。另有 43 个流程 80 个模拟请求、编辑 4 个、原文输入 6 个、暂停 2 个、部分稿保留和选文件取消 |
| 退出 | 6 种情况通过。故意拖延的替身在 2512 毫秒时结束等待，清理未确认，尚有 1 处临时目录 |
| 核心 | SwiftPM 525 项，0 失败。核心 126 项、传输 68 项及 MCP doctor 通过。隔离样本区分截图错误、慢截图 60 毫秒和识别超时 1 毫秒。正常样本 3508 毫秒读到 HELLO VISION |
| 外部窗口样本 | 使用另一个已有权限的宿主对自有双窗口测了 37 项，0 跳过，0 失败。空白外部窗口重新唤起不等口令，收起待确认的计划后重新唤起仍需确认，计数保持在 4。该项使用模拟规划器和真实样本窗口 |
| OCR 和 MCP | 断开管道后 76 毫秒退出，未返回 OCR 结果。整窗截图 125 毫秒、识别 3134 毫秒，区域截图 127 毫秒、识别 55 毫秒。交替各 40 次热定位，1.1.7 的 p50 / p90 为 10.289 / 15.271 毫秒，本版为 8.312 / 15.436 毫秒。只作本机诊断 |
| 本地开发包 | 应用、内置辅助程序、核心与客户端的 arm64 和 x86_64 切片、ad-hoc 签名及解压后字节比对通过。未安装、公证、正式归档或发布 |

构建目标为 macOS 13，未在 macOS 13 或 Intel 硬件运行。通用剪贴板、实际跨应用拖放、真实睡眠和用户切换未验证。没有改变权限或控制模式。已派发的外部点击不能撤回，仍需在目标中独立核对。

## 复查

在此检查点的源码副本和新输出目录运行。图形部分需要 Mac 图形会话。离线测试不需要 Codex 账户。模拟应用只使用自己的临时窗口。

```sh
swift test
bash scripts/test-codex-flow.sh
bash scripts/test-codex-flow.sh --summon
bash scripts/test-codex-flow.sh --summon-expiry
bash scripts/test-codex-flow.sh --keys
bash scripts/test-codex-flow.sh --pause
bash scripts/test-codex-flow.sh --items
bash scripts/test-codex-flow.sh --entry
bash scripts/test-codex-flow.sh --picker
bash scripts/test-codex-flow.sh --expiry
bash scripts/test-codex-exit.sh
XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_quick_preview.sh
app="$PWD/build/CodexTasks-dev.12/XYZLCU Quick.app"
"$app/Contents/MacOS/XYZLCUAgent" --selftest
```

自有窗口样本要求已有授权。没有额外的 1.1.7 核心参数时不做成对性能比较。

```sh
XYZLCU_TEST_CODEX=0 python3 -B scripts/identity_integration_test.py "$app/Contents/Helpers/xyzlcu-core" --quick-actions
```

以下为独立联网检查。它会向本机已登录的 Codex 提交一条固定练习要求和自有按钮名。请在适合联网时单独运行。本次实测为四行 PASS。结果可能随模型输出变化。

```sh
report=$(mktemp -d)
touch "$report/out" "$report/err"
open -n -g -W --stdout "$report/out" --stderr "$report/err" "$app" --args --selftest-codex-summon
cat "$report/out" "$report/err"
```
