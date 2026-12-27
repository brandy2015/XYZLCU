# 把几份记录汇总成一张清单

本机开发预览 `1.2.0-dev.34`，基线 `main 61df530`。[测试数据与构建摘要](CODEX_DRAFT_COLLECTION_20261227.json) · [GitHub 参考](../CODEX_REUSE.zh-CN.md)

## 用两份材料试一次

1. 打开 `build/CodexTasks-dev.34/XYZLCU Quick.app`。在空白文稿按 **⌘O** 选 [红枫组](../assets/codex-red-maple.txt)，按 **⌘N**、**⌘O** 再选 [青松组](../assets/codex-green-pine.txt)。交付目录也有同样的两个文件。
2. 点左上角文稿编号，选 **汇总文稿**。勾选一项可以单独查看它，勾选两至四份才能 **新建汇总稿**。取消不改变原稿或原要求。创建只在本机进行。
3. 先核对新稿，再按 **⌘D** 用系统听写或键入“将两份记录各写一条中文待办，按周内时间从早到晚排列。原样保留组名和星期，开始执行”。这一步会发送新稿全文和要求，可能消耗 Codex 用量。
4. 点双矩形按钮切成进度小窗。红色按钮停止后续处理。结果应先列周三的青松组，再列周五的红枫组。点进度展开，按 **⌘S** 另存为新文件。退出前请分别保存需要的版本。

| 选择前 | 选定 1 和 3，预览内容 |
| --- | --- |
| <img src="../assets/codex-collection-empty-zh-hans.png" width="350" alt="四份材料均未选中，按钮不可用"> | <img src="../assets/codex-collection-zh-hans.png" width="350" alt="勾选红枫和青松两份，只显示这两段原文和字节数"> |

[超限提示](../assets/codex-collection-limit-zh-hans.png) · [English](../assets/codex-collection-en.png) · [Deutsch](../assets/codex-collection-one-de.png) · [العربية](../assets/codex-collection-empty-ar.png)。界面图片来自四份材料的离屏 AppKit 样本。已登录 Codex 的验证单独使用三份固定记录。

## Try it in English

Open the two samples in different drafts. From the numbered menu choose **Combine drafts**, check two rows and click **Create draft**. The preview stays local until you make a request. Press **⌘D** and type or dictate “Sort both tasks by weekday, keeping the Chinese team names and weekdays, run it now”. Click the compact button to watch progress and stop. Save any versions you want to keep before quitting.

## 处理范围

- [工作区](../../Sources/IdentityProof/QuickCodexDraft.swift)只取各稿当前选中的完整版本。纯要求和未完成的分步结果不列入候选项。按文稿编号排列，正文之间用两个换行、三个减号和两个换行分隔。每份开头若有 UTF-8 编码标记，去掉一次。保留制表符、空行、组合字符和原有换行方式。总计最多 24 KiB，含分隔符。超限清空预览，不能截断建稿。
- [AppKit 工作表](../../Integrations/AgentControlCenter/QuickActionCollection.swift)初始全不选。菜单只持有文稿与版本标识。处理打开、确认和返回时，[控制器](../../Integrations/AgentControlCenter/QuickActionController.swift)复核原窗口、活动文稿、版本、要求、偏好、勾选和预览。新稿有独立的版本历史，属于未保存原文。至多同时保留五份，已有空白第五份时可直接使用。
- 每次选择只看当前版本。未勾选的材料、原有要求和写作偏好不会自动追加。正文里已有的私密信息仍会出现在新稿中，提交前请检查全文。没有自动上传、修改原文件、读取系统剪贴板或设置麦克风。

## 本机记录

- Apple Silicon，macOS 27.3，Swift 6.4.4，构建目标 macOS 13。Quick、核心和客户端为 arm64 与 x86_64 双架构，使用本地临时签名。已解包验证两个压缩包。现有 MCPDoctor 不可达分支和 CaptureFrameStateTests 两个弱引用变量警告仍在，未关闭诊断。
- [新增 8 项工作区测试](../../Tests/IdentityProofTests/QuickDraftCollectionTests.swift)。第一次将无末尾换行的原文送进生成稿的 `revisionPrompt` 检查，得到 `INVALID_DRAFT_DOCUMENT`。测试改用实际原文路径 `sourcePrompt`，保留两个入口的原校验。独立副本 8 项与 146 项 Quick 测试通过，整包 Swift 592 项通过。
- [11 个自有窗口场景](../../scripts/fixtures/QuickDraftWorkspaceChecks.swift)通过。先选 3 后选 1，精确检查模拟请求正文和要求。建稿时零次请求，显式提交一次。旧菜单、替换预览、改变复选框和提交范围均被拒绝。停止后迟到回复被丢弃。32 组离线流程全部通过，含 43 个基础场景。暂停后的补充计时实测 90.036 秒，两个口令等待实测 90.013 和 90.055 秒。
- 12 种语言、430 与 588 点宽、浅色与深色两种外观、四种选择状态，共 192 张样本。基础 CLI 126 项、协议 68 项、MCP doctor、Vision 内存样本与六项退出测试通过。退出的超时样本按预期记录清理未确认。[已有授权的测试宿主](../../scripts/fixtures/QuickActionPanelFixture.swift)使用临时双窗口和模拟规划器，53 项通过、零跳过。独立预览经 LaunchServices 报告 AX=false、ScreenCapture=false。
- 同一轮临时窗口中，整窗和区域 OCR 均找到独立定位的按钮。整窗截图耗时 127 毫秒、识别 3467 毫秒，区域截图耗时 142 毫秒、识别 53 毫秒。停止样本在关闭管道后 36 毫秒返回，未交付 OCR 结果。单次计时不能证明稳定性能或底层任务已经终止。
- [已登录 Codex 验证](../../Integrations/AgentControlCenter/QuickActionLiveChecks.swift)实际完成一次合并后的修订，六项检查通过。用程序输入一条带口令的要求，手动切到小窗，确认有停止入口。结果包含两个选中组名，周三在周五前面，没有未选组名和第一稿备注，临时导出内容相同。切回原稿再回新稿，三份原文、未发送备注、汇总前后两个版本都存在。模拟请求的逐字节检查与真实返回内容检查分别记录。
- 独立多稿场景和已登录自检各有一条 TSM 输入服务警告，单独启动预览为零。完整回归有一条同类消息。 未确定这些消息的原因。未验证真人听写、实体键鼠、全局快捷键、生产应用、Intel 实机或 macOS 13 实机。未安装、提交、发布、公证、改变系统权限、控制方式或登录启动。

## 复现

```sh
swift test --filter QuickDraftCollectionTests
swift test
bash scripts/test-codex-flow.sh --collection
bash scripts/test-codex-flow.sh --all
bash scripts/test-codex-exit.sh
```

以下可选检查会让已登录的 Codex 处理两条虚构记录。开发机另行捕获了标准输出与错误流。

```sh
open -n -g -W --env XYZLCU_DAEMON=0 --env XYZLCU_AUTOSTART=0 "build/CodexTasks-dev.34/XYZLCU Quick.app" --args --selftest-codex-collection
```
