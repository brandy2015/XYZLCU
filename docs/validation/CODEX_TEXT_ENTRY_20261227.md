# 1.2.0-dev.8 用拖入或粘贴的文字开始任务

2026-12-27 本机开发记录，基线 `main 61df530`。独立应用为 `build/CodexTasks-dev.8/XYZLCU Quick.app`。[图示与试用](../AGENT_QUICKSTART.zh-CN.md) · [逐项结果和摘要](CODEX_TEXT_ENTRY_20261227.json) · [复用与来源](../CODEX_REUSE.zh-CN.md)

## 已跑通的路径

- 打包应用由系统启动。点击新文稿的蓝色区域，在原生编辑框通过独立粘贴板放入两条虚构日程。文本与预览逐字节一致，尚无任务。随后模拟明确的收尾口令，用本机已登录的 Codex 处理一次。面板收起时，菜单显示处理状态和停止入口。完成后有未读标记。重新打开后，确认结果共两行，两组姓名与原始日期逐行匹配。切回原文仍一致，原文与结果各自导出到临时目录，逐字节读回，重复写入同一路径遭拒。
- 另经正常启动路径单独运行只到本机预览的测试。没有请求模型。独立应用辅助功能与屏幕录制均为 false。没有使用系统通用剪贴板、第三方窗口或真实文件。测试模拟按键和拖放接口，未实际使用物理键盘、鼠标跨应用拖放或麦克风。
- 练习区和已获授权的自建窗口检查独立进行。正式版未替换，无安装、发布、授权或控制模式变更。

## 实现边界

[QuickActionTextEntry](../../Integrations/AgentControlCenter/QuickActionTextEntry.swift) 用 AppKit 实现单独的拖入区域与多行编辑框。只在释放时请求拖放数据的纯文本部分，核对这次拖放的序号、目标、粘贴板名称和变更计数。拒绝移动、文件、网址、延迟交付的文件及多个项目。可以粘贴看起来像路径的普通文字，程序不会据此打开文件。文件仍须经回形针选择。系统提供方可能延迟返回数据，24 KiB 是进入原文预览的 UTF-8 上限，不保证系统读取时间与内存上限。

[QuickTextSource](../../Sources/IdentityProof/QuickTextSource.swift) 保留换行、制表符、表情符号和组合字符，不截断超长输入。拒绝空文本、禁止的控制字符和双向控制符。[QuickActionController](../../Integrations/AgentControlCenter/QuickActionController.swift) 撤销已开启的口令再进入编辑，不会因文本中出现“开始执行”而提交原文。只有主面板的下一次明确提交才发送预览内容和要求。仍受完整请求封装后 32 KiB 上限约束。菜单不展示原文。

[QuickCodexDraft](../../Sources/IdentityProof/QuickCodexDraft.swift) 把输入或拖入的原文作为未保存版本。预览占一个版本，停止后可切回或另存。选择文件的旧路径保留原有磁盘状态。退出时会检查是否需要保留未保存内容。编辑框内显式取消会放弃本次编辑，保留面板原有要求。

## 验证和排错

| 检查 | 本机结果 |
| --- | --- |
| Swift 与离线 | Swift 516 项通过。控制器 30 个场景，42 次模拟请求。退出流程 6 个场景，其中故意不响应的进程在约 2.5 秒后仍无法确认清理，按预期报告。系统文件选择面板取消通过。按钮跟进约 20 秒到期，未点击或追加请求。 |
| 原文入口 | 6 个场景、1 次模拟请求。真实 AppKit 编辑框，私有粘贴板，模拟拖放与键盘事件。验证拒绝文件和多项拖放、来源被替换、失效和重复回调、输入法组合、⌘↩ 重复键、取消、超长拒绝、停止后迟到响应。编辑中和停止后均在本应用弹窗中模拟选择保留，原文继续可见。 |
| 遇到的失败 | 退出脚本起初漏编新增文件，补入后重测。增加放弃提示的测例时，异步入口曾返回 0 却只完成 4 项。增加脚本末行校验后，同一情况被正确判失败。测试程序采用 [AppKit 外层运行循环](https://developer.apple.com/documentation/appkit/nsapplication/run%28%29) 运行[模态提示](https://developer.apple.com/documentation/appkit/nsalert/runmodal%28%29)后完整通过。两次运行期间编辑了脚本注释，运行末尾出现 shell 引号错误，两份结果作废，最终在脚本不变时复测。 |
| 真实双窗口 | 原有授权宿主操作两扇自建测试窗口。36 项通过，0 跳过。已确认按钮的读取拖延至第 20040 ms 后拒绝派发。整窗截图 126 ms、预处理 0 ms、识别 3364 ms。区域截图 129 ms、预处理 0 ms、识别 53 ms。关闭管道后 32 ms 返回且无 OCR 结果。MCP 定位各交替 40 次，开发版中位数 8.918 ms，1.1.7 中位数 10.121 ms。本轮耗时仅为样本。 |
| 其他 | 126 项核心检查、68 项身份和传输断言、MCP doctor 与独立 Vision 样本通过。12 种语言，588、430、588 点布局及文字宽高检查。离屏图片用自建数据绘制，未捕获用户桌面。 |
| 构建 | macOS 27.3 arm64、SDK 27.3、Swift 6.4.4，目标 macOS 13。应用、客户端与核心具备 arm64 / x86_64，两个压缩包解压后核对字节及 ad-hoc 签名。未测试 Intel 或 macOS 13 实机、实际休眠或用户切换。仅 macOS 菜单栏应用，无 iOS 或 iPad 场景。未新增依赖，未做发布归档、公证或发布前隐私清单审计。 |

## 复测

以下在新副本里执行。默认流程和原文测试使用模拟规划器。选择和编辑测试会显示自己的临时窗口。最后一条需要运行宿主已有权限，未提供对照版本时少一项。

```bash
swift test
bash scripts/test-codex-flow.sh
bash scripts/test-codex-flow.sh --entry
bash scripts/test-codex-flow.sh --picker
bash scripts/test-codex-flow.sh --expiry
bash scripts/test-codex-exit.sh
XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_quick_preview.sh
app="$PWD/build/CodexTasks-dev.8/XYZLCU Quick.app"
"$app/Contents/MacOS/XYZLCUAgent" --selftest
XYZLCU_TEST_CODEX=0 python3 -B scripts/identity_integration_test.py "$app/Contents/Helpers/xyzlcu-core" --quick-actions
```

仅本机预览用 `--selftest-entry`。将参数改成 `--selftest-codex-entry` 会使用已登录的账户和网络提交一次内置样本，成功时额外输出一行 PASS。

```bash
report=$(mktemp -d)
touch "$report/out" "$report/err"
open -g -n -W --stdout "$report/out" --stderr "$report/err" "$app" --args --selftest-entry
cat "$report/out" "$report/err"
```
