# 1.2.0-dev.13 悬浮进度与停止

2026-12-27 本地开发记录。基线 `main 61df530`。未发布。[本次实测数据和二进制摘要](CODEX_TASK_COMPACT_20261227.json)与[入口说明](../AGENT_QUICKSTART.zh-CN.md)。

## 在这台 Mac 的结果

通过 LaunchServices 运行打包后的独立预览，显式选择 `--selftest-codex-compact`。已有登录的 Codex 收到“请先清零，再帮我加三次”和内置按钮名。输入和按钮动作由应用内事件触发。没有录音、运行系统听写、模拟系统鼠标或发送全局键盘事件。四项检查通过，标准错误为空。

| 时刻 | 核对结果 |
| --- | --- |
| 规划 | 全面板隐藏。小窗无法成为键盘输入窗口。[AppKit 可见性](https://developer.apple.com/documentation/appkit/nswindow/occlusionstate-swift.property)报告至少部分可见。前台应用 PID 与收起前相同。 |
| 执行 | 真实计划共四步。清零和第一次加一完成后，练习计数为 1，小窗和菜单均显示正在做第 3/4 步。 |
| 停止 | 命中小窗停止按钮并调用其动作，1.6 秒后计数仍为 1。小窗显示已完成 2/4，停止按钮、回调和菜单的停止项均已撤下。前台应用 PID 仍相同。 |
| 展开 | 小窗消失，菜单标记清除。全面板保留停止提示、计数 1 和已完成进度 2/4。 |

这里只核对采样时刻。未证明窗口一直无遮挡、任意焦点切换下都置顶或用户物理点击与拖动的效果。阶段与本机时间来自任务控制器。点击已派发时仍需核对目标，停止不会撤回已发出的操作，也不能保证远端计算停止。

## 边界与回归

- 独立预览正常启动，AX 与录屏均为 false。另一已有授权的测试宿主只处理两扇自有窗口。离线规划器提供脚本化的按钮顺序，实际 AX 由工程核心执行。外部窗口审批收起后调用确认没有点击，计数仍为 4。模拟会话切换撤销计划。另一次在全面板批准三步后，观察到一次点击，计数为 5。模拟显示器休眠，小窗保留派发提示，两秒内没有后续点击。
- 一次临时窗口跑测与另一次重叠，其中一轮在前台变化时停止。舍弃重叠轮次的统计，待两轮退出后在新目录独立执行，38 项通过、0 跳过、0 失败。过期样本在 19671 ms 观察到读取、20040 ms 放行，未派发。比较同机 1.1.7 与本次版本，轮换次序的热 MCP 定位各 40 次，中位数为 9.633 与 10.463 ms，P90 为 15.157 与 15.007 ms。单机样本不能推断整体性能变化。
- 截图和 Vision 仍分别计时。全窗 137 / 3196 ms，区域 131 / 55 ms。两次匹配到独立定位的按钮。关闭 OCR 查询输入后 77 ms 返回，无结果。离线错误截图 1 ms、延迟截图 53 ms、短识别期限 1 ms、普通识别 3421 ms。超时不保证框架计算已经停止。
- 6 个小窗场景、9 次模拟请求。覆盖负屏幕坐标和空间不足、隐藏继续、计时、过期按钮、迟到回复、暂停续写、部分稿、销毁和超时报错。另有 43 个流程、80 次模拟请求，8 个主动唤起、4 个编辑、6 个原文、2 个暂停场景，以及原生分步写作、文件框取消和单次跟进过期检查。
- macOS 27.3，arm64，Swift 6.4.4，最低构建目标 macOS 13。Swift 525 项通过，核心 126 项，传输 68 项，MCP doctor 通过。CLI、核心和预览含 arm64 和 x86_64。应用与工具包解包后逐个比较可执行文件，核对架构及临时签名。未做公证或发布归档，未在 Intel 或 macOS 13 真机运行。
- 退出测试首次因编译清单缺少新文件失败。补齐后 6 项通过，故意迟退的子进程场景在 2510 ms 结束等待并保留清理未确认状态。样本自行退出后才回收测试目录。

## 布局

直接使用长菜单标题时，240 个离屏样本中 127 个至少有一行宽度超限。改成单独的阶段短文案后仍有 10 个。第二行空间不足时用展开箭头，保留可访问标签与完整提示。最终离屏检查 12 种语言、17 个状态、324 和 376 两种宽度，共 408 个图像样本均未测出这两行越界。应用内自检扩展到 21 个状态，12 × 21 × 2 共 504 组。检查文字、按钮边界、中心命中和停止条件。示例图用虚构任务与固定时间离屏绘制。

<img src="../assets/codex-compact-entry-zh-hans.png" width="588" alt="运行时可从右上角收起到小窗" />

<img src="../assets/codex-compact-zh-hans.png" width="376" alt="进度小窗" />

## 复查

在此检查点的源码副本和新输出目录运行。图形部分需要 Mac 图形会话。离线测试不需要 Codex 账户。模拟应用只使用自己的临时窗口。

```sh
swift test
bash scripts/test-codex-flow.sh
bash scripts/test-codex-flow.sh --summon
bash scripts/test-codex-flow.sh --compact
bash scripts/test-codex-flow.sh --keys
bash scripts/test-codex-flow.sh --pause
bash scripts/test-codex-flow.sh --items
bash scripts/test-codex-flow.sh --entry
bash scripts/test-codex-flow.sh --picker
bash scripts/test-codex-flow.sh --expiry
bash scripts/test-codex-exit.sh
XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_quick_preview.sh
app="$PWD/build/CodexTasks-dev.13/XYZLCU Quick.app"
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
open -n -g -W --stdout "$report/out" --stderr "$report/err" "$app" --args --selftest-codex-compact
cat "$report/out" "$report/err"
```
