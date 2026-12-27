# 选段改写后，核对上下文再生成新版本

本机预览 `1.2.0-dev.31`，基线 `main 61df530`。[验证数据和构建摘要](CODEX_EXCERPT_MERGE_20261227.json) · [固定练习文稿](../assets/codex-passage-sample.txt) · [GitHub 参考](../CODEX_REUSE.zh-CN.md)

打开「写文稿」，加载上面的练习文稿。选中第二段，点 **选段说一句**，在只有该段的新文稿里输入「改成一句提醒，保留组名和日期，开始执行」。两秒内可按 Esc 取消。提交后点小窗文字回到结果。

1. 在改写结果里点 **对照原稿**。对照两份完整预览。橙色标出原文，绿色标出新文字。文稿编号与版本标明了要合并到哪里。
2. 按 Esc 或取消，两份文稿都保留。重新打开对照并点 **生成新版本**，Quick 在原稿里新增一个版本并滚到改动处。原稿的待发要求和写作偏好还在。切换版本能看到旧稿，切换文稿能找到选段。
3. 如果原稿已改、切了版本或关掉了，重新打开需要的版本再选段。达到版本数量或长度上限时不能合并。合并不请求 Codex，不使用剪贴板，也不覆盖文件。需要保留结果时按 **⌘S** 另存。

| 选段改写结果 | 本机对照 |
| --- | --- |
| <img width="350" src="../assets/codex-merge-result-zh-hans.png" alt="改写结果中有对照原稿按钮"> | <img width="350" src="../assets/codex-merge-review-zh-hans.png" alt="合并前核对两份完整预览及高亮位置"> |

深色宽面板示例 · [改写后](../assets/codex-merge-result-en.png) · [对照原稿](../assets/codex-merge-review-en.png)。均为固定文字的离屏 AppKit 渲染。

## Review in context

Choose **Ask about selection** in a Quick document, check the selected text and submit a revision. Expand progress, open the comparison and inspect the highlighted occurrences in both complete drafts. Escape returns to the separate revision. Confirming creates one local version of the source and selects it. The previous versions, separate passage, pending source request and writing preferences remain available. Save explicitly to keep a file after quitting.

## 合并边界

- [文稿状态](../../Sources/IdentityProof/QuickCodexDraft.swift)保留来源文稿、版本身份和 UTF-16 范围。两段相同文字只改选中的那一处。关闭后复用编号、换版本、部分生成、超长、非法字符边界或版本已满均不允许借用旧对照。每篇文稿最多 20 个版本，五份工作区文稿仍由原入口管理。
- [本机对照窗口](../../Integrations/AgentControlCenter/QuickActionExcerptReview.swift)显示前后全文并定位高亮。确认时再次检查内容字节、高亮位置、版本、待发输入和写作设置。不能从过期窗口确认。对照期间阻挡背后的提交、收起和退出。
- 保留原文其它字节和段落边界，处理改写结果的格式换行，保留选区周围的空白。原文导入和生成文稿沿用各自的长度限制，拒绝截断。测试覆盖 BOM、CRLF、制表符、尾部无换行、同文异位和跨边界组合字符。

## 这台 Mac 上的实测

- macOS 27.3、Apple Silicon、Swift 6.4.4，目标 macOS 13。本地临时签名的 Quick、CLI 和核心包含 arm64、x86_64。Swift 584 项通过，其中 [9 项合并测试](../../Tests/IdentityProofTests/QuickExcerptMergeTests.swift)。核心离线 126 项、协议与消费端 68 项、MCP doctor 和隔离 Vision 样本通过。慢截图与短识别预算分别失败，正常识别读出 HELLO VISION。
- [AppKit 合并流程](../../scripts/fixtures/QuickDraftWorkspaceChecks.swift) 9 项通过，只调用一次模拟规划器。长文对照上下两处均滚到目标，生成后目标仍可见。拒绝换位高亮、预览字节变化、确认前输入与原稿变化。模拟保存位置后真实写入临时文件并逐字节核对。12 种语言、两种外观、两种宽度共 96 张离屏样本。六个退出场景通过，超出退出等待预算的样本保留未确认清理提示。
- 独立获授权宿主在两扇自有临时窗口中通过 50 项检查，使用模拟规划器。直接经 LaunchServices 启动的 Quick 预览读到 AX 与录屏均为 false。写文稿和练习不需要这些权限，此处没有验证独立 Quick 对用户应用的控制。
- 用已登录 Codex **实际改写一次**固定文稿的中段，10 项检查通过。程序输入触发 2 秒、1 秒提示，随后进入带停止按钮的小窗。返回文本保留中段组名、日期且不含两侧名字。一次取消和一次确认后，核对原稿前后段、待发要求、导出字节以及重复合并拒绝。实际调用期间出现一次 TSM 输入服务发送失败，预览启动无该消息，未定位原因。没有验证真人听写、物理按键、系统快捷键和原生保存确认。
- 在相同源码的隔离菜单样本中，分离的旧摘要仍能打开新任务，复制的暂停项仍能暂停当前任务。已记录两条回调状态。此版请使用当前面板或小窗的按钮。下一轮检查菜单项归属和隐藏进度恢复。

## 复现

```sh
swift test
bash scripts/test-codex-flow.sh --excerpt-merge
bash scripts/test-codex-flow.sh --all
bash scripts/test-codex-exit.sh
```

全部 30 组离线流程包含基础组的 43 个场景及独立的真实计时检查。离线测试使用自有界面和临时文件。下面的可选复现在已有 Codex 登录的 Mac 上运行，会发送一次内置合成段落并可能消耗额度。

```sh
open -n -g -W --env XYZLCU_DAEMON=0 --env XYZLCU_AUTOSTART=0 "build/CodexTasks-dev.31/XYZLCU Quick.app" --args --selftest-codex-excerpt-voice
```

未安装、未发布、未提交，未改权限或控制方式。未做 Intel 硬件、macOS 13 运行时、正式归档、公证或外部产品数据测试。
