# 快捷操作与后台定位 · 2026-12-26

**结论**　`1.2.0-dev.1` 可在本地独立试用。以 `main 61df530` 和已有的 OCR 工作区改动为基础。安装指南仍对应 `v1.1.7`。本轮未提交、安装、发布、修改授权、切换实际控制模式或替换已配置的 MCP 服务。

**English summary**　The ad-hoc preview opens directly in Practice. Select a visible window to discover controls, review the highlight and confirm a single AXPress. OCR in the panel only points. All 468 Swift tests and 30 checks with the unpacked core and owned AppKit windows passed. The four paired warm lookups below cover one native fixture. Dictation, third-party apps, macOS 13 and Intel hardware remain unverified.

[逐项结果与二进制摘要](QUICK_ACTIONS_20261226.json) · [中文试用](../AGENT_QUICKSTART.zh-CN.md) · [English quickstart](../AGENT_QUICKSTART.md) · [接续记录](../../codex.md#quick-actions-20261226)

## 如何体验

1. 打开 `build/QuickActions/XYZLCU Quick.app`。在菜单栏切换为简体中文后，输入框留空按回车，高亮「加一」。按 ⌘↩ 确认，计数从 0 到 1。再按回车预览下一步，按 ⌘↩ 归零。可选择只在本次运行启用 ⌃⇧Space。
2. 在顶部选择一个可见窗口。核对应用、标题和窗口编号。留空按回车或输入「有哪些按钮」可查看建议。选中建议会重新定位。也可输入「保存在哪里」「点击『导出』」或「点击『下一步』，然后点击『完成』」。单步控件名可直接输入。支持中英文短句、引号、标点和最多六步，界面有 12 种语言。
3. 确认前先看位置、窗口与标签。面板显示等待时长、步骤和 20 秒确认倒计时，外部高亮约 3.5 秒。预览过期、目标变化、重复匹配或证据不全时停止。Esc 停止后续工作，空闲时收起。关闭面板会清除当前输入和选窗。点击可能已经发出时应独立检查结果，切勿自动重试。

<img src="../assets/quick-actions-zh-hans.png" alt="本机练习区显示高亮、步骤和剩余确认时间" width="588" />

预览图由实际 AppKit 练习控件离屏渲染。面板使用本地受限语法。复杂任务可通过已授权的 MCP 客户端规划。语音入口依赖 [Mac 系统听写](https://support.apple.com/zh-cn/guide/mac-help/mh40584/27/mac/27)，本轮未调用麦克风或接入云模型。面板不保存指令历史。控件名会作为本机子进程参数传递，原有延迟统计沿用核心设置。请勿键入密码或密钥。

## 实测环境和范围

macOS 27.3 arm64，macOS SDK 27.3，Swift 6.4.4。工作区优化构建、独立应用与压缩包解压件均检查了架构和本地临时签名。Agent 以 Swift 6 编译。二进制目标为 macOS 13，包含 arm64 和 x86_64。实跑为 Apple Silicon。

| 验收 | 实际结果 |
| --- | --- |
| SwiftPM | 468 项通过，0 失败。包含 OCR 区域和识别预算、正常和迟到结果、忙时拒绝、短句解析、目标匹配和校验点击。保留既有 `MCPDoctor.swift:315` 不可达分支警告。 |
| 核心、C 客户端与 MCP | `scripts/selftest.sh` 通过。126 项核心检查，68 项身份与传输断言，另有 CLI、MCP 工具声明、拒绝路径及 doctor 检查。普通沙盒曾跳过 6 项执行者身份检查，隔离目录复跑全部执行。 |
| 真实预览包 | `--selftest` 通过，含 12 种语言、RTL、菜单结构、练习步骤、停止、编辑过期和回执校验。`--selftest-preview` 实际启动精简菜单与可见面板，通过输入编辑器、Return、⌘↩、按钮命中、收起、菜单与重开入口检查。测试事件只发往本进程。独立离屏计时实测约 20.02 秒到期，确认没有增加计数。 |
| 两个自有原生窗口 | 从应用 ZIP 解出的内置核心，`--quick-actions BASELINE_CORE` 最终 30 通过，0 跳过，0 失败。自有面板测试程序使用相同的控制器和客户端源码，选择真实窗口，使用输入编辑器与本地按键，检查可见按钮并发出动作。目标应用独立记录计数、窗口编号、文本与前台状态。 |
| 相邻回归 | 解压后的 CLI/MCP 工具通过 `--command-deadline` 6 项、`--press-capability` 9 项、`--focus-reads` 10 项。另有 `transport_deadline_test.py` 25 项通过。不同套件有共同的夹具检查，未将其相加为独立场景总数。 |
| 构建与交付 | 两个 ZIP 均通过读取、解包、逐字节比较、`codesign --verify --strict --all-architectures` 及版本检查。包含应用时另验 `--deep`。独立包使用 `com.xyztech.xyzlcu.quick.preview` 和内置核心，无需启动常驻服务。 |

## 命中、点击与停止

- 隔离编译同一组匹配样本。原基线按角色或 ID 查找 Save 时会选中 Cancel，两个同名控件可按面积决出胜者，校验点击还会把 Don't Save 命中为 Save。修复后前两种错误标签返回未找到，重复返回歧义，相反标签无法通过校验。
- `locate` 默认允许包含匹配。按钮建议限定原生可用的 AXButton，最多检查 24 个候选的动作，最多返回 8 个名称。`resultLimitMayTruncate=true` 表示可能还有其他候选。建议与定位均不会点击。按钮建议排除同名、禁用和系统窗口操作按钮。实测加入第二个同名按钮后，旧预览在同一窗口内也被拒绝。
- 固定 `window_id`。MCP `locate` 可使用 `buttons=true` 或使用 `text`、`exact=true`、`ax_only=true` 和 `point=true`。用户核对后，将当次 `match` 传给 `locate_click` 的 `expect_match`，去掉 `point`。仅当 `canPress=true` 且重新核对目标通过时才可按一次。比较摘要覆盖进程出生时间、窗口、会话、标签、位置等可观察状态，不能代替授权或识别所有内容完全相同的控件替换。20 秒有效期由面板管理。普通 `locate-click` 默认完整标签，可显式选择包含匹配。
- 面板确认路径仅用 AXPress。直接命中的 `checked_click` 跳过整树扫描与截图，错位时先查 AX。AX 错误、重名、禁用目标或角色约束禁止以 OCR 绕过。传统无预览命令仍有自己的受限回退路径。点击回执 `effectVerified=false`，业务效果必须另行读回。
- 夹具中的四次预期计数变化依次来自 MCP 预览点击、校验点击、第二窗口 CLI 点击和第一窗口面板点击。预览、停止、切换、歧义和禁用拒绝均未增加计数。另检查了 23 组格式异常的 MCP 参数和进程内 Guide 拒绝。没有向真实应用发出操作。
- 面板停止时关闭对应管道并使旧回执失效。测试在 AX 读取已开始时暂停夹具，关闭管道再放行，确认拒绝且没有新增点击。面板另在读取进行中点击停止，随后选择建议并单次确认。最后一轮允许 OCR 的查找在管道关闭后 68 ms 返回停止，无识别结果。此观测无法确定关闭时处于哪个阶段。已进入的同步调用可能继续，不能推断回滚或再次执行是安全的。

## 速度对照

从 `61df530` 隔离提取原始源码，按相同优化方式构建 1.1.7。每轮两条常驻 MCP 连接均预热两次，再交替调用 40 次，核对同一个 AppKit 窗口、按钮标签、角色、ID 和 AX 来源。测量自写入请求至收到完整一行回执。单位为毫秒。跨窗口、首次启动、长 AX 树和语音任务的表现另计。

| 轮次 | 1.1.7 中位 / P90 | 开发版中位 / P90 | 中位耗时降低 |
| --- | --- | --- | --- |
| 工作区 1 | 8.801 / 9.876 | 7.461 / 9.686 | 15.2% |
| 工作区 2 | 8.511 / 9.762 | 7.349 / 9.499 | 13.7% |
| 解包 1 | 8.572 / 11.359 | 7.038 / 10.025 | 17.9% |
| 解包 2 | 8.032 / 9.533 | 7.344 / 8.915 | 8.6% |

另一次保留专注会话、限定窗口编号的 20 次读取中位 12.18 ms，P90 为 17.241 ms。参数和会话开销不同，未混入上表。

## Vision OCR 与期限

- 保留之前的裁剪边界和超时修复。真实窗口测试曾发现局部识别的坐标多偏移 17、187 点，正好等于区域原点。现按实际像素裁剪边界和补边换算，窗口内与全局坐标只加一次偏移。越界返回 `OCR_INVALID_REGION`，没有输出文本块。用于定位的识别超过 256 个原始观察时拒绝继续。
- 最终解包件使用自有窗口和真实 ScreenCaptureKit、Vision。整窗截图 126 ms，准备 0 ms，识别 3135 ms，CLI 总计 3334 ms。按钮区域截图 135 ms，准备 1 ms，识别 49 ms，CLI 总计 258 ms。两次均与独立 AX 位置比对。其他轮次整窗识别曾达 51657 ms，截图 133 ms。截图与识别的耗时应分开解释。
- `bash scripts/test-vision.sh` 使用内存图片和真实 Vision。模拟截图错误保留退出码 2，模拟慢截图 52 ms 后报告期限耗尽，给识别 1 ms 预算时约 1 ms 返回 75 / `COMMAND_DEADLINE_EXPIRED`。随后同进程成功读出 HELLO VISION，耗时 3334 ms。早期受限环境中的 Vision Code 8 及 30 秒外层测试超时均有记录，窗口验收单独给 CLI 留出 135 秒，未延长产品的命令期限。
- 识别预算沿用单调命令期限，过期请求尽力取消，丢弃迟到成功和错误，提供方返回前保留占用。进程内可能收到 `OCR_RECOGNITION_BUSY`。可交互请求等待时以最多 75 ms 为一个检查间隔。初次停止检查不再重复消耗同一段时间。截图有独立的同步等待，未承诺整条命令硬中断。

## 复查与限制

以下命令从项目根目录运行。测试使用新建私有目录。全链路验收需要已有的辅助功能和屏幕录制授权，未授权会列出跳过原因并以阻塞错误结束。禁止 Python 优化模式，避免移除断言。未传旧核心时省略一条配对测速。

```sh
set -eu
work="$(mktemp -d)"
XYZLCU_ADHOC=1 XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_quick_preview.sh "$work/preview"
swift test --scratch-path "$work/swift"
export CFFIXED_USER_HOME="$work" XYZLCU_SOCKET="$work/unused.sock" XYZLCU_DAEMON=0 XYZLCU_AUTOSTART=0
app="$work/preview/XYZLCU Quick.app"
"$app/Contents/MacOS/XYZLCUAgent" --selftest
"$app/Contents/MacOS/XYZLCUAgent" --selftest-preview
bash scripts/selftest.sh
bash scripts/test-vision.sh
XYZLCU_INTEGRATION_REPORT="$work/quick.json" python3 -B scripts/identity_integration_test.py "$app/Contents/Helpers/xyzlcu-core" --quick-actions
python3 -B scripts/transport_deadline_test.py build/xyzlcu-core build/xyzlcu
```

早期菜单英文状态条重叠、点击回执缺少全局事件计数、夹具路径别名、测试命中坐标系和前台状态断言均已修正并复跑。一次外部鼠标移动造成的跳过未计为通过。一次构建中源码变化导致只产出 arm64，已在源码固定后重新构建并分别核验两个架构。

预览包在隔离目录以测试入口实际启动。外部窗口操作由源码一致的面板测试程序和解包后的核心完成。实际从访达启动时的权限归属、实体快捷键、麦克风听写、任意第三方界面、Safari 跨进程 AX、登录启动、Intel 与 macOS 13 实机均未验收。项目为原生 macOS AppKit，未涉及 iPad 或 UIScene。预览内未发现独立隐私清单。本轮没有进行发行归档、Developer ID 签名、公证、商店政策或隐私申报审核。退出预览即可停止使用，正式安装保留。
