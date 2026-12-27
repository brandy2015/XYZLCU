# XYZLCU 单应用整合验证

2026-12-27 · M62 本机 · `2.0.0-rc.2` · build 46 · [预发布版](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.2)

基线是 `8ce06adf6f9946c0838d02bf4159a54c27fc7cf2`（[已发布的 RC1](../release-notes/v2.0.0-rc.1.md)）。下列本机记录对应打包发布前的安装验证。[RC2 发布说明](../release-notes/v2.0.0-rc.2.md)和 GitHub 上的通用包对应最终分发版本。历史 RC1 和稳定版渠道保持原样。测试机为 Apple Silicon，macOS 27.3（26C62），Xcode 27.3，macOS SDK 27.3，Apple Swift 6.4.4。主程序与任务核心的编译目标均为 macOS 13，分别构建 arm64 和 x86_64。

## 操作入口

- 打开 **XYZLCU.app** 进入 Codex 写文稿。同一个进程管理操作中心、任务面板和进度小窗。应用名、显示名和面板标题均为 **XYZLCU**，保留标识符 `com.xyztech.xyzlcu.agent.control`，可执行文件仍为 `XYZLCUAgent`。
- 从菜单栏选 **Codex 任务** 重开面板，或从空白文稿点 **说一句，进小窗**。输入或用系统听写说“帮我拟一份周会提纲，开始执行”。出现倒计时后可按 Esc 取消。普通输入按回车提交。打开应用、点任务摘要或重新打开应用不会自动开启口令或发送请求。
- 菜单里的任务摘要、暂停、恢复小窗、**停止当前任务** 仍校验当前任务和控件身份。停止阻止后续步骤，已派发的外部操作需单独核实。**任务设置** 包含快捷键、口令、小窗、按钮预览及权限状态。快捷操作仍可离线使用。操作中心原有的接管、急停、Guide、剪贴板、更新和就绪检查保留。
- 单应用 ZIP 带 `Contents/Helpers/xyzlcu-core`。任务优先使用该副本。通用包也将同一份核心嵌入主应用，同时附带命令对。本轮未替换外部 CLI 或 MCP，未启用登录启动、调整隐私授权或改变控制模式。

## 本机清理和安装

| 项目 | 处理前 | 处理后 |
| --- | --- | --- |
| Spotlight 匹配的相关应用 | 44，包括 39 个项目构建、已安装的任务应用和主程序、3 份历史解压应用 | 1，只有 `/Applications/XYZLCU.app` |
| LaunchServices 相关路径去重 | 186，包含暂存目录中的测试构建 | 1，同一安装路径 |
| 文件名称匹配 `*xyzlcu*quick*` 的旧 ZIP | 确认 40 份 | Spotlight 0 条，全部仍可从原路径读取 |
| 运行中的旧任务程序 | 两个版本的空白编辑器 | 两个均正常退出，未强制结束进程 |
| 运行中的整合版 | 0 | 1 个主程序，普通启动后读到 XYZLCU、写文稿、Codex 已选中与“说一句，进小窗” |

先按路径、所有者、可执行文件和包标识区分程序。退出前两次核对旧面板，没有输入内容或运行中任务。安装包和旧版解压副本分别保留在本机私有的 `~/Library/Application Support/XYZLCU/Backups/` 下，恢复包已解压、逐文件比较并验证代码签名。原项目构建副本均有字节一致的原 ZIP。其他临时构建使用独立去重校验。完成核对后清理 250 份暂存展开副本，包含不在索引内的临时测试构建，不能与搜索结果数相加。

历史项目产物转存到 `build/Archive.noindex/`，RC1 资产保存在同级的 `assets.noindex`，原目录位置用相对符号链接保留。核对 120 份摘要记录和全部 368 个文件，原路径可读，内容相同。只注销目标路径，未重建全局索引。正式安装时在同一文件系统交换目录，验证新应用和旧版本，保留原签名版备份。正常启动后重新查询两套索引和进程。结果反映测试时点。

## 应用与任务验证

| 检查 | 实测结果 |
| --- | --- |
| Swift Package 和包版本 | 599 项 Swift 测试通过，0 失败。另有 7 个 Python 版本用例通过。 |
| 构建及归档 | 旧脚本转发到新脚本成功。首轮同时传两个架构给本机 `lipo -verify_arch` 被拒绝，改为逐架构检查后重新打包通过。应用、内置核心均含两个架构。ZIP 解压后签名、文件内容和可执行位与实际安装一致。 |
| 构建拒绝路径 | 相对目标、已有目录、悬空符号链接、缺失核心、1.1.7 错版核心被拒绝。沙箱中的旧核心签名检查未通过，正常系统环境复核签名通过，随后由版本检查明确拒绝。混用自检参数退出码为 2。 |
| ZIP 清单 | 真实交付 ZIP 通过。10 份隔离变体被拒绝，覆盖多应用、额外目录、重复条目、错误标识、错名、错版本、缺核心、不可执行、核心内容改变和本地化资源改变。 |
| `--selftest` | 12 种语言的操作中心与任务设置、停止状态、文稿及面板布局通过。 |
| `--selftest-unified` | LaunchServices 实际启动通过。共用菜单、只读权限项、编辑器、中文组字、⌘D、一次口令、设置、失效按钮、审批和被动重开通过。该自检隔离服务。该进程当时的辅助功能和屏幕录制预检均为 false。 |
| 离线交互 | `--panel-phrase` 6 个场景、`--one-phrase` 7 个场景通过，共 10 次模拟请求。退出脚本覆盖移动进度、全文口令、旧菜单拒绝和 6 种退出路径。超时模拟保留未确认清理状态。 |
| 已安装版真实 Codex | 使用 ChatGPT 自带且已登录的 Codex CLI，向内置练习提交一次合成计数要求，15 项检查通过。 |
| 普通启动与状态 | 打开实际安装路径，检查应用与面板名称、默认模式及输入焦点。外部 1.1.7 客户端、核心和控制状态文件摘要未变化。 |

真实练习从面板点一次口令按钮，在程序自有编辑器输入“请先清零，再帮我加三次”及提交口令。任务在后台规划，显示浮动进度，前台应用未改变。展开详情后小窗回到拖动位置，失效的停止按钮与菜单副本被拒绝。在第 3 步预览时从菜单停止，保留完成 2/4、计数 1，未执行后续加一。再次查看任务可读到停止结果。

## 复测

从仓库根目录在新的输出目录构建。默认目录已存在时，请给构建脚本传入新的绝对目录，并调整验包路径。脚本不会安装应用。自检命令面向已核对来源的本地构建，运行图形自检需要有效的图形会话。

```sh
XYZLCU_SIGN_IDENTITY=- bash build.sh
bash scripts/build_xyzlcu.sh
python3 -B scripts/test_unified_app.py "$PWD/build/XYZLCU-2.0.0-rc.2/XYZLCU-2.0.0-rc.2.zip"
swift test
python3 -B scripts/verify_bundle_version_test.py
bash scripts/test-codex-flow.sh --panel-phrase
bash scripts/test-codex-flow.sh --one-phrase
bash scripts/test-codex-exit.sh
```

使用已安装的整合版检查界面。以下命令不会向 Codex 提交任务。先保存文稿并正常退出正在使用的实例，避免测试窗口干扰输入。

```sh
app="/Applications/XYZLCU.app"
codesign --verify --strict --deep --all-architectures "$app"
"$app/Contents/MacOS/XYZLCUAgent" --selftest
open -n -g -W "$app" --args --selftest-unified
mdfind 'kMDItemContentType == "com.apple.application-bundle" && kMDItemFSName == "*xyzlcu*"cd'
```

真实练习另用 `--selftest-codex-panel-phrase`，会发送一次内置请求，可能消耗用量。脚本不会开启系统听写。普通用户也可选**练习**，点**说一句，进小窗**，输入“请先清零，再帮我加三次，开始执行”，观察进度，在需要时停止。

## 发布归档复核

发布构建共用主应用的编译和签名入口。内置任务核心在外层签名前复制，签名后与命令行核心逐字节比对。RC2 不再单独发布 Quick。新验包器要求完整的辅助程序路径、执行权限与内容一致，拒绝多余的应用和重复条目。RC1 的既有归档及 10 个异常样本按原布局复测通过。新增版本边界用例后，8 项版本测试和 599 项 Swift 测试通过。

从标签的干净检出目录中，用 GitHub 下载的通用 ZIP 和同版 SHA256SUMS 重验。以下命令假定文件位于 `$HOME/Downloads`，不会执行包里的程序。

```sh
version=2.0.0-rc.2
commit="$(git rev-parse "v$version^{commit}")"
zip="$HOME/Downloads/xyzlcu-v$version-macos-universal.zip"
sums="$HOME/Downloads/SHA256SUMS"
python3 -B scripts/verify_release_archive.py --archive "$zip" --checksums "$sums" --version "$version" --commit "$commit"
python3 -B scripts/verify_release_archive_test.py "$zip" "$sums" "$version" "$commit"
```

## 本机安装记录与限制

下面的摘要仅用于识别发布前安装的本机应用。GitHub 通用 ZIP 由标签源码重新构建，摘要以发布页的 `SHA256SUMS` 为准。

| 本机交付物 | SHA-256 |
| --- | --- |
| `XYZLCU-2.0.0-rc.2.zip` | `53b44fe5a1c87a6c54e1a54e6fd79dc5a3462c9e77d0b81c4852749ed49ef188` |
| `Contents/MacOS/XYZLCUAgent` | `2459bf71f959457f5d0680536ce9d825d9b475339a6881792638513745c21334` |
| `Contents/Helpers/xyzlcu-core` | `0c205ab164f2e7bdfb5f9e64d906f9fe3790970ed00135ffc7185299a624ed12` |

本机替换的是原 Developer ID 签名的 1.1.7 主应用。RC2 采用 ad-hoc 签名，未公证，原有系统授权可能不适用。若要恢复，先保存文稿并退出，在备份目录核对 `SHA256SUMS` 和 `paths.tsv`，解压 `XYZLCU-1.1.7-installed.zip`，验证签名后将主应用放回原位置。旧任务面板单独保留在备份 ZIP 中，日常使用无需展开。只验证了恢复副本，未执行生产回滚。

本轮未验证系统麦克风听写、真实外部应用按钮派发、Safari 跨进程 AX、登录启动、Intel 实机、macOS 13 实机或其他 Mac。未对本机执行正式安装器覆盖升级。
