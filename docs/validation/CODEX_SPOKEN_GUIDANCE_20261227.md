# 暂停写作后，补一句再继续

本机开发预览 `1.2.0-dev.24`，基线 `main 61df530`。[数据、检查结果和构建摘要](CODEX_SPOKEN_GUIDANCE_20261227.json) · [参考的开源实现](../CODEX_REUSE.zh-CN.md)

## 在这台 Mac 上使用

1. 保存工作并退出旧版 Quick，打开 `build/CodexTasks-dev.24/XYZLCU Quick.app`。从菜单栏选择「这次说一句，显示进度小窗」。
2. 在写文稿面板用键盘或已开启的系统听写输入“分步完成，写一份周五评审邀请和一张会后清单，开始执行”。会使用已登录的 Codex，可能产生用量。
3. 开始写第一项时点小窗的暂停键。等它显示已暂停，点进度文字展开。已完成的项目会保留。只有一项且已开始写时没有下一项可暂停。
4. 按补充框旁的 **⌘D**，等界面显示 1:30。输入“每项写两行，继续执行”。收尾口令前保留逗号或空格。两秒内改口会重新计时。再次按 ⌘D 可撤下计时，任务仍然暂停。要结束任务，按 **Esc** 或点**停止**。
5. 继续后可点双矩形回到小窗。普通手动补充仍可直接输入要求，按回车或点**继续**。没有开启等待时，写下“继续执行”只会作为补充的原文。

<img src="../assets/codex-spoken-guidance-zh-hans.png" width="430" alt="写完第一项后补充要求，显示 1/3 和两秒倒计时，旁边仍有继续和停止。" />

上图由 Quick 控件在本机离屏绘制。应用不申请麦克风权限。[Mac 听写](https://support.apple.com/zh-cn/guide/mac-help/mh40584/27/mac/27)由使用者开启。自动提交后，任务、原文、已完成部分和去掉口令的新要求可随余下各项送往 Codex。任务最多一次规划和三项写作，补充不单独发起规划。

## 实际验证

| 范围 | 观察 |
| --- | --- |
| 旧版对照 | 相同规划样本暂停在 0/2。修改前补充框未处理 ⌘D，2.36 秒后总请求仍为 1。修改后提示出现，总请求为 2，第二次请求的原任务保持不变，补充字段精确等于“后面每项两行”。 |
| 本机登录的 Codex | 固定任务由本程序的 AppKit 编辑器输入。无需勾选或按回车，真实 Codex 规划两项。小窗暂停在 1/2，等 1.2 秒后展开。按面板 ⌘D 追加第二项必须出现“海棠”的要求，观察到 0:02 和 0:01，无需再按继续。测试主动点回小窗。第一项含“青松”，逐字节保持不变，“海棠”仅出现在第二项。合并为一版，临时文件独立导出比对通过。共 9 条 PASS。 |
| [解析](../../Tests/IdentityProofTests/QuickResumePhraseTests.swift) | 5 项通过。覆盖口令重复、缺少分隔符、标点、控制符、双向控制字符和 UTF-8 长度。原始提交口令仍按原来的分隔规则处理。 |
| [AppKit 暂停流程](../../scripts/fixtures/QuickWritingPauseChecks.swift) | 8 个场景通过，共 5 次模拟请求。覆盖旧文字、键盘重复、输入法组词、改口、手动回车、切到其他字段、隐藏、失焦、模拟屏幕睡眠、静默改字和目标切换。最后一项开始前按 Esc，保留 2/3。独立 90 秒等待如期到期，迟到文字没有发出下一项。 |
| 绘制与启动 | 12 种语言、430 和 588 点宽、两种外观、三个状态共绘制 144 张样本，抽查中英文及阿拉伯语布局。自检核对按钮点击区域、文字高度和间距。独立预览启动回报 AX=false、ScreenCapture=false。 |
| 自有双窗口 | 独立已有授权的测试宿主执行 49 项，全部通过。全窗口和区域识别均命中正确按钮，边界外区域为空。单独的模拟规划器通过真实 AX 操作自有计数器。 |
| 回归 | Swift 561 项、离线面板 23 组、退出 6 项通过。基础流程为 43 项、80 次模拟请求。CLI 126 项、结构化传输 68 项和 MCP doctor 通过。Vision 样本区分截图错误、截图耗时和识别时限。 |

## 实现与边界

[任务控制器](../../Integrations/AgentControlCenter/QuickActionController.swift)仅在真正停下且无写作进程等待回复时允许开启。90 秒预算内只处理新输入的单行补充。倒计时结束时复核暂停标识、任务、原始要求、草稿版本、选择、编辑器、窗口、组词状态和原始字节。仅一个入口继续原有的写作循环。超过 2048 字节的要求不会发送。补充后提示整体太大时会保持暂停，允许缩短。停止只能阻止后续工作，不保证已发送请求的远端执行立即停止。

[保存面板的上轮记录](CODEX_DRAFT_KEYS_20261227.md)另作核查。直接向自建系统面板调用 `ok` 的样本在 19 秒看门狗到期时退出，另一个面板上的合成回车未完成确认，4 秒后取消。[Apple 的限制](https://developer.apple.com/documentation/appkit/nssavepanel/ok%28_%3A%29?changes=__4_5)说明不能用代码按下这个按钮。保留人工选择路径，未把模拟回调或临时文件比对当作真实系统确认成功。

本机 arm64 macOS 27.3、SDK 27.3、Swift 6.4.4，最低目标 macOS 13。应用、CLI 和核心验证了两种架构、本地临时签名与 ZIP 解包一致性。未安装、提交、发布、公证或改变控制模式及系统权限。未验证真实听写、实体按键、全局快捷键、生产应用、物理睡眠、Intel 设备或 macOS 13 运行。关闭开发预览后可重新打开此前版本。

## 复现

```sh
swift test
bash scripts/test-codex-flow.sh --spoken-guidance
bash scripts/test-codex-flow.sh --guidance-expiry
bash scripts/test-codex-flow.sh --all
bash scripts/test-codex-exit.sh
```

以下可选测试会通过本机已登录的 Codex 发送固定评审任务、补充和生成的首项，涉及三次请求，可能产生用量。完成时应看到 9 条 PASS。

```sh
app="build/CodexTasks-dev.24/XYZLCU Quick.app"
report="$(mktemp -d)"
touch "$report/out" "$report/err"
open -n -g -W --stdout "$report/out" --stderr "$report/err" "$app" --args --selftest-codex-spoken-guidance
cat "$report/out" "$report/err"
```
