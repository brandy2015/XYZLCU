# XYZLCU 2.0 RC1

2026-12-27 · `2.0.0-rc.1` · macOS 应用版本 `2.0.0` · 构建 `45` · [GitHub 预发布版](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.1)

## 第一次使用

从[预发布页](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.1)下载独立 Quick 压缩包，解压后打开 `XYZLCU Quick.app`。在空白「写文稿」面板点 **说一句，进小窗**。键入下面的要求，或用 Mac 已启用的系统听写输入。

> 分步完成，写一份周会提纲和一份会后待办清单，开始执行

两秒倒计时结束后，已登录的 Codex 会先规划再分项写作，可能产生网络请求和账户用量。看到进度后可以继续做别的事。Quick 本身不录音。取消倒计时按 Esc。

| 你想做什么 | 操作和结果 |
| --- | --- |
| 看进度 | 看小窗或菜单栏，点摘要展开计划。拖过的小窗在同一任务中能回到原处。 |
| 改后续要求 | 分步写作期间点暂停，等当前项完成，补充要求后继续。 |
| 立刻停止后续步骤 | 点红色停止，或在菜单选择「停止当前任务」。已完成的稿件保留，已发送的请求和点击无法撤回。点 × 只收起界面。 |
| 只试流程 | 在「练习区」点同一按钮，输入“请先清零，再帮我加三次，开始执行”。这条要求也会送到 Codex。需要离线使用时选择「快捷操作」。 |
| 操作其他应用 | 在具备辅助功能权限的宿主中按 ⌘K 明确选窗，核对独立显示的窗口编号与每一步，再确认计划。每份计划都需要确认。 |

新任务不继承旧进度小窗的位置和控制按钮。移动完整面板、屏幕睡眠或可用显示区域发生变化时，原位置可能失效。OCR 分开处理截图失败和识别超时，停止等待后丢弃迟到的识别内容。

## 交付范围

应用、命令行和核心均标记为 `2.0.0-rc.1`。Quick 应用内置核心。候选包使用 ad-hoc 临时签名，未公证。现有稳定版安装说明仍按 v1.1.7 执行。详见[下载包与校验值](release-notes/v2.0.0-rc.1.md)。要退出试用，先保存所需文稿，再从菜单退出 Quick。

[中文入门](AGENT_QUICKSTART.zh-CN.md) · [本机验证与边界](validation/XYZLCU_2_0_0_RC1_20261227.md) · [GitHub 参考](CODEX_REUSE.zh-CN.md) · [版本清单](RELEASE_CANDIDATES.md)

## GitHub pre-release

Open the standalone Quick app and choose **Write a draft** or **Practice**. Enter one instruction using the keyboard or macOS Dictation. The signed-in Codex CLI plans the work and may use your account quota. Follow the active task in the floating window or menu. Pause between draft items to change instructions. Stop keeps completed items and prevents subsequent actions. Check any previously dispatched action in the target application before deciding what to do next.

The candidate keeps the floating window position for a single task. External button actions require Accessibility, an explicit window choice and confirmation of the complete plan. See the [quickstart](AGENT_QUICKSTART.md) and [test evidence](validation/XYZLCU_2_0_0_RC1_20261227.json). The [pre-release](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.1) is ad-hoc signed and unnotarized. The stable version remains v1.1.7.
