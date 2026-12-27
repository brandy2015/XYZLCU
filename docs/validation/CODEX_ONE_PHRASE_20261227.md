# 这次说一句，显示进度小窗

本地开发预览 `1.2.0-dev.20`，`main 61df530` 上的未提交改动。详见[实测数据与开发包摘要](CODEX_ONE_PHRASE_20261227.json)。

## 本机试用

本地开发预览的两项偏好都可以保持关闭。选好空白写作或练习区，在菜单栏选**这次说一句，显示进度小窗**。等 1:30 倒计时出现后，用系统听写或键入要求。中文界面的结尾口令是“开始执行”。

| 场景 | 一句话 | 可以观察到什么 |
| --- | --- | --- |
| 练习区 | 请先清零，再帮我加三次，开始执行 | 稳定约 0.8 秒后自动提交，浮动小窗和菜单栏都能看进度。点红色按钮阻止后续步骤 |
| 写文稿 | 分步完成，写一份评审邀请和一份会后清单，开始执行 | 两秒倒计时内可按 Esc 取消。自动提交后先规划，再依次写作。还有下一项时可在小窗请求本步结束后暂停 |

自动提交时复用[原有小窗](CODEX_AUTO_COMPACT_20261227.md)与[分步暂停](CODEX_COMPACT_PAUSE_20261227.md)。点击进度文字回到面板。手动按回车会在完整面板提交，× 收起后任务仍运行。停止无法撤回已经发出的请求或操作。

## 范围

- [菜单](../../Integrations/AgentControlCenter/ControlCenter.swift)仅在独立预览提供入口。打开前刷新并生成一个与当前目标和请求关联的菜单项。取用后失效。旧项、旧控制器或换回同编号的旧选择都不能触发新等待。
- [任务面板](../../Integrations/AgentControlCenter/QuickActionController.swift)在显示前后都检查输入、所选任务、等待状态和实际接收键盘输入的编辑器。有草稿、原文、输入法组词、未提交内容、未读结果、待确认计划、外部目标或手动勾选分步时不能通过该入口替换现有工作。
- 失焦、收起、Esc、切换任务、休眠或到期后需重新主动开启。一次入口不改变两项启动偏好。明确关闭已有的自动小窗选项，会撤销本次待触发的小窗切换。已有外部目标的审批路径不变。

## 实测

- [真实 Codex 样本](../../Integrations/AgentControlCenter/QuickActionLiveChecks.swift)由 LaunchServices 在后台打开重新签名的开发预览。现有登录状态下只发一条虚构练习区要求。两项偏好均关闭，用程序触发菜单项，再向自有 AppKit 编辑器输入合成文字，无回车或手动收起。规划开始后小窗可见、主面板隐藏，前台进程未变。菜单与小窗同为 3/4 时触发小窗停止，1.6 秒后仍为已完成 2/4、计数 1。重开后保留回执并清除标记。6 条断言结果通过，标准错误为空。
- [离线样本](../../scripts/fixtures/QuickSummonChecks.swift)中 7 个单次入口场景、6 次合成请求。覆盖迟到结果、暂停、停止、旧目标、单次消费、回车抢先、组词、已有原文和失焦。单独等待满时限，在 1:30、1:00、0:59、0:01 核对倒计时，实测 90.023 秒 后失效。迟到输入没有请求。
- 最初直接执行离线测试程序时，第一项的组合断言失败。逐项拆开后发现前台从其他进程变成测试程序。让启动事件先处理 350 毫秒，此后要求首次显示前必须有独立的前台应用，在显示面板、进入小窗、完成练习三次取样时都保持原身份。本项只调整测试初始化，未在实际产品中延迟输入。运行中手动切换前台可能影响此检查。
- `swift test` 545 项通过。[离线应用](../../scripts/test-codex-flow.sh) 18 组完成，其中基础组 43 个场景、80 次模拟请求。6 项退出检查通过，故意拖延的子进程仍按原设计在约 2.5 秒时报告清理未确认。CLI 126 项、传输 68 项、MCP doctor 和 Vision 截图与识别分段测试通过。
- 独立授权宿主的自有窗口 44 项全部通过，外部目标在计划前和审批时都拒绝单次入口。自有窗口全图识别的截图与识别耗时分别为 134 和 3249 毫秒，区域分别为 132 和 54 毫秒。两次采样不能推断稳定性能。独立预览自身回读 AX 和屏幕录制均为 false。
- Mac arm64，macOS 27.3，SDK 27.3，Swift 6.4.4，最低编译目标 macOS 13。主程序、内嵌核心及 CLI 双架构逐项校验通过。两份压缩包解压核对一致。12 种语言离屏自检和启动验证通过。本地临时签名，没有发布、安装、归档公证或改变权限。
- 未测实体麦克风、系统实际听写、物理键鼠、菜单展开后物理点击、系统快捷键注册、真实睡眠、第三方业务窗口、Intel 硬件和 macOS 13 真机。检查只覆盖程序触发的自有控件及测试数据。

## 复查

在此检查点的源码副本和新输出目录运行。图形部分需要 Mac 图形会话。离线测试不需要 Codex 账户。模拟应用只使用自己的临时窗口。

```sh
swift test
bash scripts/test-codex-flow.sh --one-phrase
bash scripts/test-codex-flow.sh --once-expiry
bash scripts/test-codex-flow.sh --all
bash scripts/test-codex-exit.sh
XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_quick_preview.sh
app="$PWD/build/CodexTasks-dev.20/XYZLCU Quick.app"
"$app/Contents/MacOS/XYZLCUAgent" --selftest
```

自有窗口样本要求已有授权。没有额外的 1.1.7 核心参数时不做成对性能比较。

```sh
XYZLCU_TEST_CODEX=0 python3 -B scripts/identity_integration_test.py "$app/Contents/Helpers/xyzlcu-core" --quick-actions
```


下面是独立的真实 Codex 验证。只在允许联网时单独执行。它使用本机已登录的 CLI，发送一条固定练习区要求「请先清零，再帮我加三次」进行规划，涉及一次真实请求。运行期间请给临时面板留出键盘焦点，等待它自行收起和退出。

```sh
report=$(mktemp -d)
touch "$report/out" "$report/err"
open -n -g -W --stdout "$report/out" --stderr "$report/err" "$app" --args --selftest-codex-one-phrase
cat "$report/out" "$report/err"
```
