# 打开主面板，直接说一句

本机开发预览 `1.2.0-dev.33`，基线 `main 61df530`。[验证数据与构建摘要](CODEX_PANEL_PHRASE_20261227.json) · [复用决定](../CODEX_REUSE.zh-CN.md)

1. 打开 `build/CodexTasks-dev.33/XYZLCU Quick.app`。点空白文稿或练习区提示旁的 **说一句，进小窗**。
2. 看见 1:30 后，用 Mac 听写或键入整句。写文稿可试“分步完成，拟周会提纲和三项会后任务，开始执行”。分步会先规划，再逐项起草，最多四次请求。练习区可试“请先清零，再帮我加三次，开始执行”。等待口令时点波形或按 Esc 取消。手动回车仍留在主面板。
3. 自动提交后小窗可看进度、点红色按钮停止。点文字展开。已完成的部分保留。点 × 会隐藏面板，菜单的 **显示悬浮进度** 可以找回当前任务。停止后仍需核查任何已派发的外部动作。
4. 按钮只用于当前空白文稿或练习区。已输入文字、组词、已有文稿、已有任务、选了分步复选框、选了外部窗口时均不接管。原菜单、⌘D 和两个唤起偏好继续有效。

| 直接开始 | 等待一句话 |
| --- | --- |
| <img width="355" src="../assets/codex-phrase-button-zh-hans.png" alt="空白写文稿和说一句进小窗按钮"> | <img width="355" src="../assets/codex-phrase-pending-zh-hans.png" alt="一分三十秒内可用听写或打字，收尾口令为开始执行"> |

[练习区深色界面](../assets/codex-phrase-practice-zh-hans.png) · [English](../assets/codex-phrase-button-en.png) · [Armed](../assets/codex-phrase-pending-en.png) · [Русский](../assets/codex-phrase-practice-ru.png) · [العربية](../assets/codex-phrase-button-ar.png)。图片来自 AppKit 离屏样本，倒计时和提示由界面样本设定。真实任务另行验证。

## Try it in English

Choose Practice, leave the field blank and click **One phrase**. After the timer appears, type or dictate “Reset, then add one three times, run it now”. Automatic submission brings up floating progress. Click Stop to prevent subsequent steps or the progress text to expand. A manual Return stays in the main window. Quick uses the text supplied by macOS and never turns on the microphone.

## 工程与验证边界

- [面板](../../Integrations/AgentControlCenter/QuickActionController.swift)复用现有一次口令、编辑器校验、计时、执行和停止逻辑。只在主动使用入口后等待一句话，不会在启动时收音或扫描剪贴板。[界面](../../Integrations/AgentControlCenter/QuickActionView.swift)在当前入口被撤销或替换后，拒绝旧控件触发的新动作。
- [原生离线测试](../../scripts/fixtures/QuickSummonChecks.swift)增加六个场景，四次模拟请求。覆盖旧按钮、切换、收起、Esc、已有文字、输入法组字、示例、原文、本地模式、手动回车、练习与分步写作。停止后忽略迟到正文。
- 实际 Apple Silicon、macOS 27.3、Swift 6.4.4，目标 macOS 13。双架构 Quick、核心和客户端本地临时签名，两个压缩包均解包核对。Swift 584 项、核心离线 126 项、68 项协议检查、MCP doctor、Vision 隔离样本、六项退出与菜单归属测试通过。基线源码已有 MCPDoctor 不可达分支和 CaptureFrameStateTests 两个弱引用变量的编译警告，未关闭诊断。
- [已授权测试宿主](../../scripts/fixtures/QuickActionPanelFixture.swift)使用模拟规划器和两扇临时窗口，53 项通过，零跳过。切换到外部目标后原入口隐藏、禁用，人工投递旧动作没有产生请求，独立计数仍为 4。真实 Quick 经 LaunchServices 报告 AX=false、ScreenCapture=false。
- [已登录 Codex 的练习](../../Integrations/AgentControlCenter/QuickActionLiveChecks.swift)通过 14 项检查。先点按钮、取消并核对旧动作失效，再从新按钮以程序文字启动一次四步计划。自动小窗显示，移动、隐藏、找回后前台未变。第三步预览时停止，计数停在 1、回执保留 2/4。只在自有练习区运行，未验证外部生产窗口、实体键鼠、实体屏幕切换、真人听写、系统全局快捷键或真正的睡眠。
- 没有安装、提交、发布、更改控制方式或系统权限。未覆盖 Intel 实机、macOS 13 运行时、公证或发布归档。

## 遇到的问题

- 430 点宽的英文说明在增加按钮后曾溢出。缩短提示，保留回车提交和空白预览的区别。俄语练习标题位于 80 点的控件内，文字本身的测量值未包含单元格内边距。改按单元格需求测量，分配到 84 点，保留四位数字和两个操作按钮。阿拉伯语提示先显示阿拉伯语动词。12 种语言的两种宽度和两种外观、空白与等待状态合计 192 张样本。
- 首次六场景均有结果，但脚本没有认出新组的结束标记。添加专用结束行校验后单独重跑。真实应用首轮在发送任何练习请求前失败，测试将已从窗口移除的按钮视为应标记隐藏。五次独立观测显示旧按钮均已分离并禁用、当前按钮已隐藏并禁用。修正自检后同时核对旧控件无父视图、无窗口、无动作、无目标，菜单和实际应用路径复测通过。
- 首轮全套离线流程在暂停等补充要求时提前结束。原合并断言无法给出原因。[计时样本](../../scripts/fixtures/QuickWritingPauseChecks.swift)增加实际耗时、焦点、编辑器、备注一致性和请求数诊断，仍按原标准判断。单独重跑为 90.019 秒，90 个样本，保持原备注及暂停，迟到输入没有触发请求。完整回归的同一场景用时 90.093 秒，取得 90 个样本，任务保持暂停，备注相同。第二次完整运行 31 组全部通过，含 43 个基础场景和 80 次模拟请求。另两项 90 秒口令检查实测 90.045 和 90.057 秒，均未因迟到文字新增请求。
- 单项程序输入样本记录过 6 条 TSM 输入服务发送失败，首轮全套中也有 4 条。完整回归第二轮此类消息为 0 条。 没有证据判断该信息与计时失败相关。本次本机交付目录中的预览启动和登录 Codex 实测均未打印此错误。

## 复现

```sh
swift test
bash scripts/test-codex-flow.sh --panel-phrase
bash scripts/test-codex-flow.sh --guidance-expiry
bash scripts/test-codex-flow.sh --all
bash scripts/test-codex-exit.sh
```

下面是可选的已登录自检，会交给 Codex 一次固定练习计划，可能消耗用量。开发机的测试还单独保存了标准输出与诊断。

```sh
open -n -g -W --env XYZLCU_DAEMON=0 --env XYZLCU_AUTOSTART=0 "build/CodexTasks-dev.33/XYZLCU Quick.app" --args --selftest-codex-panel-phrase
```
