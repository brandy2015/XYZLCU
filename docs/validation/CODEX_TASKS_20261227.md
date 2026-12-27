# Codex 任务 · 2026-12-27 本机验收

**结论**　`1.2.0-dev.2` 开发预览已通过 macOS LaunchServices 正常启动。在没有显式指定登录目录的情况下，应用复用本机已登录的 Codex，完成练习、后台任务、停止、提纲与正文生成。独立应用的辅助功能和屏幕录制均显示未授权。两个受控 AppKit 窗口的后台点击由已有权限的独立测试宿主验证。

**English summary**　The standalone preview used the existing Codex login when opened through LaunchServices. Practice, stopping, background progress, drafting and file export passed. The standalone permission probe returned false for both Accessibility and Screen Recording. The separate native fixture used an authorized test host. Its results apply to that context.

[逐项结果与摘要](CODEX_TASKS_20261227.json) · [中文入门](../AGENT_QUICKSTART.zh-CN.md) · [English quickstart](../AGENT_QUICKSTART.md) · [GitHub 参考](../CODEX_REUSE.zh-CN.md) · [交接](../../codex.md#codex-tasks-20261227)

<img src="../assets/codex-tasks-zh-hans.png" alt="四步练习计划，第三步进行中" width="588" />

图为原生面板离屏绘制的练习状态，使用固定样本和示例时间。实测另以进程退出、界面状态、文件回读及夹具独立计数为据。

## 范围

- 主分支基线 `61df530`，保留此前 OCR 和 [快捷操作开发版](QUICK_ACTIONS_20261226.md)修改。工作区未提交。未安装、发布、开启权限、切换控制模式或改动已配置的 MCP。未登记登录项。独立预览使用 `com.xyztech.xyzlcu.quick.codex`，在工程生成目录内自带配套核心。
- 实测 macOS 27.3、Apple Silicon、Swift 6.4.4、SDK 27.3、`codex-cli 0.180.0-alpha.5.1`。通过本机临时签名的两个架构编译和验签。最低构建目标 macOS 13。Intel、macOS 13 和不同 CLI 版本未实跑。项目为 macOS AppKit 与 SwiftPM，无 iOS 场景或 iPad 适配变更。未新增音频采集、权限声明、依赖包或外部登录服务。没有执行商店归档、公证或发行检查。
- 首个双架构核心构建期间有输入仍在编辑，Intel 编译中断。源码固定后重新构建了两个架构。最终 CLI、核心、独立应用及压缩包解压件均核对了实际架构、临时签名和字节一致性。正式安装指南继续使用 v1.1.7。

## 实测

| 项目 | 实际结果 |
| --- | --- |
| Swift 与核心 | SwiftPM 496 项，0 失败。CLI 自检 126 项，身份及传输断言 68 项，另有严格锁、MCP 和 doctor 检查。AppKit 使用 Swift 6 及 warnings-as-errors 类型检查通过。SwiftPM 仍有原有 `MCPDoctor.swift` 不可达代码与 `CaptureFrameStateTests.swift` 弱引用变量警告。 |
| 输入与界面 | 12 种语言自检通过。离屏绘制 36 个固定样本并抽查中文、英文、德文和阿拉伯文。启动时焦点在文稿输入框，输入法合成期间不提交，收起重开保留文字。逐步练习、⌘↩、命中区域、菜单重开、只读权限子菜单通过。 |
| 普通启动的最终应用 | `open -g -n -W` 启动实际开发包，未覆盖 `HOME` 或 `CODEX_HOME` 的联网验证完成。规划时收起，菜单栏有进度，菜单停止后计数保持 0。新练习加到 1 时点停止，保留 2/4，两秒内未再加。 |
| 口令和后台 | 通过本地 AppKit 编辑器插入合成文字。口令待提交时按 Esc 可取消，光停顿不提交。加入收尾口令后只送一次，收起面板后练习完成复位和三次加一，最终计数为 3。未开启麦克风，未实测实体按键或真实听写。 |
| 写作 | 真实两轮请求，先看到提纲及 2/2，再得到只读、可选择的完整正文。收起和空闲 Esc 保留文稿。使用同一文件写入函数在临时目录另存、拒绝覆盖、逐字节回读 UTF-8。未自动操作系统保存对话框。 |
| 双窗口 | 32 项通过，0 跳过，0 失败。使用同一核心与当时的面板源码独立编译，之后补充了预览权限菜单和状态提示。核对窗口、应用、运行实例、标签、按钮、控件未裁切及计数。两步确认前为 4，收起后 4 → 5 → 6，重开保留回执。另一份三步计划第一次派发后立即停止，计数保持 7，保留 1/3，观察两秒未追加点击。目标未进入前台。 |
| Vision | 内存样本分开验证截图失败、截图用尽预算、识别超时和正常识别。受控窗口的全图采集 136 ms、识别 3827 ms，区域采集 131 ms、识别 56 ms。两次均匹配独立定位的按钮。该次测量含冷启动差异，不能据此推算普遍加速比。 |

## 复用与操作边界

使用 ChatGPT 应用内经过路径和签名核对的 CLI。通过 [Codex 非交互接口](https://learn.chatgpt.com/docs/non-interactive-mode)传入结构化输出约束。规划使用用户输入及最多八个原生按钮标题。写作第二轮还会发送第一轮提纲。模型返回的步骤只能引用本次候选编号，最多六步。工具、额外消息、未知事件、截断、异常退出或不合约的数据会阻止后续执行。当前只兼容实测事件子集。Codex 可能使用网络和账户额度。临时目录、只读模式和事件校验不能保证服务端无记录或所有受管服务均已关闭。

确认前冻结窗口、控件和匹配摘要。20 秒从最早的核对开始计算。纯高亮不派发点击。确认只对同一个有序计划生效。每次按键前重查目标，只有匹配的 AXPress 可以继续。成功回执只表示本地派发。请在目标应用核实真实结果，遇到不确定回执不要自动重放。

单次 Codex 请求预算为 90 秒，包含等待本机执行队列的时间。写作包含两次请求。停止阻止后续操作，关闭当前核心的控制管道，使旧任务回调失效，并尝试中断本次只读规划子进程。旧规划子进程退出后才释放它的临时目录和占用。已派发的点击、同步 IPC 与服务端处理可能继续。不会为抢时间终止 AX 写入者、目标进程或其他会话。

[Mac 听写](https://support.apple.com/zh-cn/guide/mac-help/mh40584/27/mac/27)由用户自行启用。口令按钮只检查文本，包括手工键入和粘贴。一次启用持续最多 90 秒。失焦、收起或 Esc 解除。本机使用 [AXIsProcessTrusted](https://developer.apple.com/documentation/applicationservices/1460720-axisprocesstrusted) 和 [CGPreflightScreenCaptureAccess](https://developer.apple.com/documentation/coregraphics/cgpreflightscreencaptureaccess()) 做权限观察。预览菜单可定位应用，不会自动申请或授予权限。

## 复现

在干净的本地工作副本中使用新的输出目录。以下自检可离线完成。可见面板会短暂打开，退出时保留已安装的版本。

```sh
swift test
XYZLCU_SIGN_IDENTITY=- XYZLCU_ADHOC=1 bash build.sh
bash scripts/selftest.sh
bash scripts/test-vision.sh
bash scripts/build_quick_preview.sh "$PWD/build/CodexTasks"
app="$PWD/build/CodexTasks/XYZLCU Quick.app"
codesign --verify --deep --strict --all-architectures "$app"
"$app/Contents/MacOS/XYZLCUAgent" --selftest
"$app/Contents/MacOS/XYZLCUAgent" --selftest-preview
```

以下命令单独启用真实 Codex。仅在允许使用已登录账号处理合成任务时执行。第二条会创建两个临时 AppKit 窗口，只允许操作本次夹具，需测试宿主已有相应权限。只有提供已核对的 1.1.7 本地核心作为额外位置参数才会做第 32 项配对性能检查。

```sh
"$app/Contents/MacOS/XYZLCUAgent" --selftest-codex
CODEX_HOME="${CODEX_HOME:-$HOME/.codex}" XYZLCU_TEST_CODEX=1 python3 -B scripts/identity_integration_test.py "$app/Contents/Helpers/xyzlcu-core" --quick-actions
```

当前未覆盖真实第三方业务窗口、Safari 跨进程 AX、登录启动、长期驻留和生产数据。退出独立预览即可停止使用。保留旧版开发目录，不需要移动已安装应用或删除用户资料。
