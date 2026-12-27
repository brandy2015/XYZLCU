# 同一份文稿沿用写作要求

本机预览 `1.2.0-dev.26`，基线 `main 61df530`。[实测数据和构建摘要](CODEX_WRITING_STYLE_20261227.json) · [复用的项目与做法](../CODEX_REUSE.zh-CN.md)

## 先试一份消息

1. 保存文稿，退出旧版 Quick。打开 `build/CodexTasks-dev.26/XYZLCU Quick.app`。在“写文稿”点“拖入选中文字，或点此输入原文”，填“青松组周五评审新原型，请提前准备演示稿。”，确认本机预览。
2. 点任务框内的图钉，输入“第一行以‘会前提醒’四个字开头，只写一句。”，点**应用**。核对任务框下方的蓝色一行。此时尚未发送。
3. 输入“整理成一则简短中文团队消息，保留组名和日期。”，按回车。此操作会将这份原文、任务和本稿要求发给 Codex，可能产生用量。点进度小窗按钮可收起，点红色停止可停止后续处理。
4. 切回“原文”检查。点图钉可改写或移除。**取消**保留上一次设置。新建文稿时原稿和它自己的要求留在原位。

<img src="../assets/codex-style-sheet-zh-hans.png" width="404" alt="打开图钉后可以检查或移除本稿要求。" />

<img src="../assets/codex-style-active-zh-hans.png" width="430" alt="图钉亮起，发送提示下方可看到本稿要求，输入框和原文彼此独立。" />

上图为应用控件离屏绘制的示例。[英文深色编辑框](../assets/codex-style-sheet-en.png) · [英文深色正文](../assets/codex-style-active-en.png)。图片中的要求与登录测试使用的文字不同。

## 发送范围

- [图钉编辑面板](../../Integrations/AgentControlCenter/QuickActionWritingStyle.swift)只针对已有正文。设置限单行、最多 512 字节 UTF-8，排除空白、换行、方向控制符和纯不可见内容。较长的摘要可悬停或打开图钉查看全文。输入法尚未确认的候选字不会作为设置提交。
- [写作请求](../../Sources/IdentityProof/QuickCodexDraft.swift)将本稿要求单独放进 `writing_style`。同一稿的旧版、生成稿、部分稿共用，分步规划和各项写作都可带上。提示指定本次任务和暂停时的补充优先。模型执行效果以实际结果为准。没有设置的原有提示逐字节兼容。
- 只在本机应用的内存工作区保留设置，关闭本稿或退出后清除。保存与复制仍只导出所选正文，模型可能在正文里体现这些要求。收起、切换不等于关闭。提交后对方可能已处理请求，停止不能撤回已经发送的内容。
- [控制器](../../Integrations/AgentControlCenter/QuickActionController.swift)在取用正文前检查文稿版本、实际文本视图、UTF-8 正文、说明和要求。首次请求前、返回后再次核对。分步计划获准显示后卡片改为步骤，后续沿用本轮材料。预览不符就拒绝继续，恢复原稿供用户复核，绝不重发。

## 证据

- **提交差异**。隔离样本只替换可见正文，保留版本 0。未加检查的候选构建产生 1 次模拟请求，内容仍为旧文。修复后相同条件产生 0 次。隐藏发送说明或开始准备规划后改变正文也未发请求。另一次在模拟请求已经发出后改变正文，迟到回复未产生新版本。均为主动构造的视图差异，未观察到用户数据被发送。
- **真实 Codex**。本机已登录的 CLI 接收固定评审文字和单独要求，1 次请求，5 条检查通过。结果开头为“会前提醒”，保留“青松”和“周五”。原文无变化，结果与临时导出逐字节相同。小窗进度和停止入口可见，换版后可移除要求。
- **离线**。[9 个界面场景](../../scripts/fixtures/QuickDraftWorkspaceChecks.swift)共 7 次模拟请求。[6 个新增数据测试](../../Tests/IdentityProofTests/QuickWritingStyleTests.swift)覆盖长度、编码、不同文稿、旧提示兼容、分步和补充。初次检查要求旧回调恢复原输入焦点，已改为检查新内容未被覆盖。新增两个用例后同步修正脚本的结束计数。
- **回归**。Swift 567 项，离线界面 25 组，其中基础流程 43 项、80 次模拟请求，退出场景 6 项。命令行 126 项、结构化传输 68 项、MCP doctor 和 Vision 样本通过。已授权宿主中的自有双窗口检查 49 项通过、0 项跳过。独立 Quick 的辅助功能与录屏仍均为 false。12 种语言、两档宽度、两种配色和三个状态共 144 张控件渲染，抽查中英、德语和阿拉伯语样本。
- **环境**。本机 arm64 macOS 27.3、SDK 27.3、Swift 6.4.4，构建目标 macOS 13。应用、CLI 和核心均为本地临时签名的 arm64 与 x86_64 二进制，验证签名和解包一致性。未实测真人听写、物理按键、系统另存框的人工确认、Intel 设备或 macOS 13。未安装、发布、公证、提交或更改系统授权与控制模式。退出后可打开 dev.25 回退。

## 复现

```sh
swift test
bash scripts/test-codex-flow.sh --writing-style
bash scripts/test-codex-flow.sh --all
bash scripts/test-codex-exit.sh
```

以下命令会用本机登录的 Codex 发送一次内置样本，可能产生用量。

```sh
app="build/CodexTasks-dev.26/XYZLCU Quick.app"
report="$(mktemp -d)"
touch "$report/out" "$report/err"
open -n -g -W --stdout "$report/out" --stderr "$report/err" "$app" --args --selftest-codex-writing-style
cat "$report/out" "$report/err"
```
