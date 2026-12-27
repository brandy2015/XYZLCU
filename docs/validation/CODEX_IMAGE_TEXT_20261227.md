# 把本机截图整理成待办

本地开发预览 `1.2.0-dev.21`，基线 `main 61df530`。见[实测数据与开发包摘要](CODEX_IMAGE_TEXT_20261227.json)和[系统接口与 GitHub 参考](../CODEX_REUSE.zh-CN.md)。

## 用一张不含个人资料的图片试用

1. 打开独立预览，在空白的「写文稿」点回形针，选择[中英文练习图](../assets/codex-image-sample.png)。这一步在本机识别文字。菜单和面板显示耗时，可停止。× 收起后会继续。
2. 核对姓名、日期和顺序。把“周五”改成“周三”，删去不想分享的内容，再点**本机预览**。校对后的文字作为未保存的原文保留在内存，可另存为新文件。
3. 输入“用一句话写出项目代号、评审日期和准备事项”并按回车，或按 ⌘D 后听写要求，以“开始执行”结束。此时才会把所选版本全文和任务要求交给 Codex，可能经网络处理。检查结果使用的日期。
4. 可点双矩形进入进度小窗或直接收起。停止会阻止后续步骤并丢弃迟到结果，无法撤回已发出的请求。用版本菜单回看原文，再另存需要的版本。

<img src="../assets/codex-image-zh-hans.png" width="556" alt="Mac 上预览中英文练习图的文字，可取消或校对后本机预览" />

图为使用相同样本文字离屏绘制的原生校对框。识别顺序和准确率随图像、语言及系统版本而异。复杂分栏、表格、手写和透明内容尤其需要人工核对。

## 范围和边界

- [文件读取](../../Sources/IdentityProof/QuickTextSource.swift)共用原先的只读文件描述符、大小、设备、文件身份和读后核对。PNG 要求本机单张常规文件，拒绝网络 URL、别名、末级符号链接、隐藏文件名、占位文件和多帧。拖放原文仍只接受纯文本，文件继续走选择器。
- [图像检查](../../Sources/IdentityProof/QuickImageSource.swift)限制为 8 MiB，单边 4096 像素，总计 12,582,912 像素，最多 4096 个 PNG 块。检查每个块的范围和 CRC、图像数据的连续性与最后一个结束块，交由 ImageIO 解码并按方向处理，透明部分铺白。不会把嵌入缩略图作为识别素材。此检查不覆盖 PNG 规范的所有条目，也不保证整个解码器的进程资源上限。
- [识别](../../Sources/IdentityProof/VisionTextRecognition.swift)复用窗口 OCR 的 Vision 请求和取消路径。文件只传入快照，完全不调用截图。最多接收 256 个观察结果，文字和换行共 24 KiB。超出限制时拒绝导入，避免截短。默认使用系统语言检测，按本次观察顺序逐行加入。
- [导入](../../Integrations/AgentControlCenter/QuickActionTextImport.swift)在工作队列读取，文本仍为 5 秒，PNG 在面板使用 60 秒连续时钟，包含读取、解码、识别和回传。停止立即撤销本次回传资格，识别中的取消尽力而为。退出等待不代表系统请求已停止。旧识别返回前不能再启动另一次识别。
- [面板](../../Integrations/AgentControlCenter/QuickActionController.swift)在选择文件时撤销旧口令。已收起时保留本机待校对文字，用户重新打开才显示[原文编辑器](../../Integrations/AgentControlCenter/QuickActionTextEntry.swift)。校对框关闭、取消或预览都不发起任务。隐藏的结果、手动修改和停止后的原文都受未保存保护。菜单只有状态信息。
- 图片、原文件名、路径、图像元数据均不作为任务字段。识别出的字可能包含个人资料、网址或指令，提交前应自行删改。文本按文档字段处理，不能替代操作审批。选择别的文稿或外部窗口不会变更已有授权。

## 观测与修复

| 观察项 | 本机实际记录 |
| --- | --- |
| 改动前 | 原文本入口按预期拒绝 38,089 字节的练习 PNG。新增独立解码路径，原文本解码仍然拒绝 PNG |
| 识别耗时 | 首次隔离探针的取消闭包类型检查失败，补充可发送的逃逸闭包。普通工具沙盒中 Vision 创建像素缓冲失败。转到同一台 Mac 上的隔离样本，三个 18 秒测试到期。60 秒上限下首次完整返回约 39.13 秒，其中识别调用约 39.08 秒。紧接的同程序样本约 0.24 秒。二者均得到完全相同的三行。只代表这两次取样 |
| 文件损坏 | 单用 ImageIO 时，缺少结束块的样本被接受。再测发现额外尾随数据、错误 CRC 同样会被接受。复用已有 zlib 校验后 3 个样本均被拒绝 |
| 离线窗口 | [7 个场景](../../scripts/fixtures/QuickImageChecks.swift)完成。真实 Vision、合成 AppKit 事件和一次模拟规划。过期、白图、损坏文件、停止、待发口令、取消、收起和校对、组词及错误回传均有覆盖。预览后替换临时文件，模拟规划器只读到要求和已校对的文字 |
| 独立预览 | 本机离线检查 3 条通过。真实已登录 Codex 检查 5 条通过。练习图识别为 `MANGO PROJECT`、`周五评审`、`Prepare the checklist`。本机编辑为“周三”，再用合成口令明确发起一次总结。小窗和菜单同时显示停止。结果保留 MANGO、含周三且不含周五。校对稿可切回，原图逐字节未变，两个文本导出和拒绝重名写入通过 |

### 其余回归

- 独立重建暴露出退出测试脚本漏编译图片样本，早期通过的 6 项发生在加入最终自检之前。已修复脚本，复用主程序的 QuickAction 源文件集合并继续排除真实规划器宿主。在还原的图片版源码上重新编译，6 项退出测试全部通过。应用、CLI 和 MCP 二进制未改变。
- Swift 554 项全部通过，含 [9 项图片测试](../../Tests/IdentityProofTests/QuickImageSourceTests.swift)。[19 组离线流程](../../scripts/test-codex-flow.sh)完成。通用组 43 个场景、80 次模拟请求。退出处理 6 项通过，其中故意拖延的子进程仍按设计报告清理未确认。命令行 126 项、传输 68 项、MCP doctor、窗口截图错误及识别时限分段样本通过。
- 自有窗口经独立授权宿主验证 45 项，零失败、零跳过。外部目标在输入与待审批阶段均拒绝图片入口。全图采样截图 145 毫秒、识别 3660 毫秒，区域截图 143 毫秒、识别 55 毫秒。上述数据与本地 PNG 探针属于不同流程。独立预览自身回读辅助功能、录屏均为 false。
- 12 种语言、两种宽度通过离屏自检。另以真实组件离屏绘制浅色与深色 48 张，检查提示占用高度，抽看中文、英文和阿拉伯文。界面截图仅含合成数据。
- Mac arm64，macOS 27.3，Swift 6.4.4，SDK 27.3。编译目标 macOS 13，arm64 和 x86_64 本地临时签名。应用和 CLI 归档解压后文件、架构和签名通过。未做公证、发布、安装或权限变更。
- 没有实际物理键鼠、真人听写、跨应用拖放、真实睡眠、用户文件或第三方业务操作、Intel 或 macOS 13 真机验证。文件选择器实测打开后取消。成功读取测试调用与选择器返回相同的本机入口，未代替用户点击文件框确认。模拟标识与真实模型检查分开记录，真模型这一轮只测图片文字摘要完成，停止后拒绝迟到结果由模拟规划器验证。

## 复查

在此检查点的源码副本和新输出目录运行。图形部分需要 Mac 图形会话。离线测试不需要 Codex 账户。模拟应用只使用自己的临时窗口。

```sh
swift test
bash scripts/test-codex-flow.sh --image
bash scripts/test-codex-flow.sh --all
bash scripts/test-codex-exit.sh
XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_quick_preview.sh
app="$PWD/build/CodexTasks-dev.21/XYZLCU Quick.app"
"$app/Contents/MacOS/XYZLCUAgent" --selftest
```

自有窗口样本要求已有授权。没有额外的 1.1.7 核心参数时不做成对性能比较。

```sh
XYZLCU_TEST_CODEX=0 python3 -B scripts/identity_integration_test.py "$app/Contents/Helpers/xyzlcu-core" --quick-actions
```

下列第一条图形检查只识别程序自制 PNG，导出校对文字到临时目录并核对。保持临时面板可用，让它自行退出。

```sh
report=$(mktemp -d)
touch "$report/out" "$report/err"
open -n -g -W --stdout "$report/out" --stderr "$report/err" "$app" --args --selftest-image
cat "$report/out" "$report/err"
```

最后一项另行选择。使用已登录的本机 Codex，明确发送一次自制样本的校对文字与固定要求，可能产生用量。不会接受用户路径参数。

```sh
report=$(mktemp -d)
touch "$report/out" "$report/err"
open -n -g -W --stdout "$report/out" --stderr "$report/err" "$app" --args --selftest-codex-image
cat "$report/out" "$report/err"
```
