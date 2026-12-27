# 从菜单栏停下当前任务

本机预览 `1.2.0-dev.28`，基线 `main 61df530`。[测试数据和构建摘要](CODEX_STOP_AND_TIME_20261227.json) · [开源参考](../CODEX_REUSE.zh-CN.md)

**此检查点只建议试用内置练习和文稿。** 隔离测试另发现大面板按钮跨任务复用的问题。菜单栏的修复没有覆盖大面板，后续版本单独处理。没有在用户窗口试验旧操作。

## 一句话开始，随后从菜单栏停止

1. 保存并退出旧版 Quick，打开 `build/CodexTasks-dev.28/XYZLCU Quick.app`。选择“练习区”。为留出操作时间，在菜单栏勾选“按钮预览多留 1 秒”。
2. 用空白输入打开菜单里的“这次说一句，显示进度小窗”。等倒计时出现，用系统听写或键入“请先清零，再帮我加三次，开始执行”。提交可能消耗已登录 Codex 的用量。
3. 如果计划是清零和三次加一，等到第 3 步预览，选择菜单里的“停止当前任务”。查看小窗与完整面板，确认已完成 2/4 且计数为 1。人工点击时间与实际规划均会影响结果。
4. 停止后不会开始后续步骤。已经完成的内容保留，对外部窗口已经发出的操作仍可能完成。任务换了请重新打开菜单。

## 旧菜单动作

| 场景 | 先前的行为 | 本次核对 |
| --- | --- | --- |
| A 已停止，B 接收相同的任务文字，通过 AppKit 再派送 A 的旧菜单动作 | 动作路由成功，B 也停了，B 的停止入口消失 | 路由成功，B 继续执行且仍可停止 |
| 未通知界面中间态，相同进度从任务 B 换到 C | 未单独测旧版 | 重新生成停止入口，旧入口与已重建菜单无权停止 C |
| 持有正确任务标识的菜单项副本 | 未单独测旧版 | 已登录 Codex 练习中拒绝副本，当前菜单项成功停止 |

[控制器](../../Integrations/AgentControlCenter/QuickActionController.swift)复用该次任务或本机读取的 UUID。[菜单栏](../../Integrations/AgentControlCenter/ControlCenter.swift)同时核对菜单、具体菜单项、启用状态和当前任务。只在用户先前明确启用时才管理停止快捷键。自动测试不注册全局快捷键。[独立测试宿主](../../scripts/fixtures/QuickActionQuitFixture.swift)保留旧菜单项后显式投递其动作，这能验证处理路径，不能证明系统在实际点击时会这样排序。

## 等待补充时的执行用时

用同一分步写作流程暂停两次。点暂停到当项结束之间的工作继续计时。进入“已暂停”后才扣除等待。恢复时重新开始累加。同一任务暂停及继续不更换停止身份。90 秒口令倒计时、20 秒确认和 Codex 子进程超时均独立。

| 隔离样本 | 已累计的暂停等待 | 显示的执行时间 | 实测允许区间 |
| --- | ---: | ---: | ---: |
| 更改前第一次恢复 | 2308 ms | 3 秒 | 1 秒 |
| 更改后第一次恢复 | 2313 ms | 1 秒 | 1 秒 |
| 更改后第二次恢复 | 4435 ms | 2 秒 | 2 秒 |

另一次[小窗返回测试](../../scripts/fixtures/QuickCompactChecks.swift)从开始到恢复共 2430 ms，包含两秒续写倒计时。小窗和大面板均显示 2/3，执行时间显示 0 秒，取整前不足一秒。时间只影响界面显示。详见[两次暂停检查](../../scripts/fixtures/QuickWritingPauseChecks.swift)。

## 验证范围

- 从正常启动环境运行已登录的 Codex，用自有输入框接收固定合成文字，实际产生四步练习计划。9 项检查通过。小窗保持非激活，前台应用未变。第 3 步预览经过 900 ms 时仍未加第二次。随后旧副本无效，当前菜单动作停止，等待后计数保持 1，收据为 2/4，重开面板清除角标。
- 首次全套测试在 `--summon-expiry` 的组合断言失败。历史输出无法确定是哪一项。仅在测试夹具中增加耗时、焦点、分秒标签和结束状态记录，不改门槛。完整重跑的结果如下。另用固定调度延迟复现了计时偏移，不能据此断定首次失败的原因。
- 572 项 Swift、27 组 AppKit 离线测试，包括 43 个基础场景和 80 次模拟请求。菜单归属与 6 项退出检查通过。命令行 126 项、结构化身份及传输 68 项、MCP doctor、Vision 截图与识别样本通过。
- 已授权的独立宿主验证自有双窗口 49 项，零跳过。单独启动 Quick 的辅助功能和录屏读数均为 false。没有变更授权、控制模式或登录启动。
- arm64 Mac，macOS 27.3、SDK 27.3、Swift 6.4.4，目标 macOS 13。应用、核心与命令客户端包含 arm64 和 x86_64，已核对本地临时签名及 ZIP 解包。未安装、公证、发布、提交，未测实体按键、麦克风、真人听写、全局热键、个人窗口、Intel 或 macOS 13 真机。

## 复现

```sh
swift test
bash scripts/test-codex-flow.sh --active-time
bash scripts/test-codex-flow.sh --return-progress
bash scripts/test-codex-flow.sh --all
bash scripts/test-codex-exit.sh
```

以下命令使用已登录的 Codex 提交一次固定练习，可能产生用量。检查 9 行 PASS 和标准错误。

```sh
app="build/CodexTasks-dev.28/XYZLCU Quick.app"
report="$(mktemp -d)"
touch "$report/out" "$report/err"
open -n -g -W --stdout "$report/out" --stderr "$report/err" "$app" --args --selftest-codex-menu-stop
cat "$report/out" "$report/err"
```
