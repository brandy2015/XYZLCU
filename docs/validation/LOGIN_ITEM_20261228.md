# XYZLCU 登录时自动启动

2026-12-28 · [预发布版 2.0.0-rc.3](https://github.com/brandy2015/XYZLCU/releases/tag/v2.0.0-rc.3) · build 47 · 基线 [RC2 提交 8895609](https://github.com/brandy2015/XYZLCU/commit/8895609753d7bee4d55c2291533b44fa726b83a3)。RC2 及稳定版的安装包保持原样。

## 在 Mac 上使用

从菜单栏点 **XYZLCU → 登录时自动启动**。未注册时不打勾，点击后仅请求一次。系统确认后显示勾选，再点可取消。取消不退出当前应用。首次启动、切换语言和打开菜单都不会自动注册。启动方式不影响「自动保活」、控制模式或权限。

- 显示**待批准**时，点击进入系统设置，由账户所有者决定是否批准。
- 显示**登录时自动启动（系统设置）…**时，系统没有提供可确认的开关状态。点击进入「登录项」，在「登录时打开」下用 **+** 选择已安装的 XYZLCU.app，或选中条目用 **−** 移除。以系统列表为准。使用前建议将唯一的应用副本放进「应用程序」，避免把临时展开位置加入列表。[Apple 登录项说明](https://support.apple.com/zh-hans/guide/mac-help/mtusr003/27/mac/27)
- 收到登录启动事件时只显示菜单栏入口，不显示任务面板和首次引导，不自动提交口令或恢复任务。手动打开、重开或点「Codex 任务」仍可进入面板。登录时系统恢复上次窗口和显式登录项属于不同启动来源。

## 实现边界

- 应用最低版本 macOS 13。使用 [SMAppService.mainApp](https://developer.apple.com/documentation/servicemanagement/smappservice/mainapp) 和 [系统状态](https://developer.apple.com/documentation/servicemanagement/smappservice/status-swift.enum)，只处理当前用户的主应用。没有新增依赖、登录辅助应用、LaunchAgent、开机守护服务或本地开关副本。
- 在应用启动回调内检查 `kAEOpenApplication` 的 `keyAEPropData`，仅 `keyAELaunchedAsLogInItem` 走静默入口。依据本机 SDK 的 `AERegistry.h`，并对照 [LaunchAtLogin-Modern 的事件判断](https://github.com/sindresorhus/LaunchAtLogin-Modern/blob/main/Sources/LaunchAtLogin/LaunchAtLogin.swift)。注册状态本身不决定本次启动来源。
- 启动、激活和展开主菜单时从系统读回状态。主线程只更新界面，系统读写在独立任务中串行处理。一次操作重新核对当前状态和用户意图，完成或失败后再次读回。菜单重建拒绝旧入口。5 秒后只提供系统设置，保留正在执行的请求直到返回，不重放。不把超时当成系统取消。退出时撤销尚未派发的请求，已调用的系统操作不能保证撤销。
- 本项目为原生 macOS 菜单栏应用，UIScene 和 iPad 窗口配置不适用。本次没有增加隐私授权、权限说明、数据库或遥测。使用 SDK 27.3 编译，目标 macOS 13.0。

## 本机结果

| 观察项 | 结果 |
| --- | --- |
| Swift 包及版本校验 | 599 项 Swift 测试、8 项 Python 版本测试通过。菜单应用由独立脚本编译。 |
| 本地应用包 | 只有 XYZLCU.app，标识符和内置核心保持一致。应用及核心均为 arm64 和 x86_64，两个架构的最低系统均为 13.0。签名完整性、ZIP 结构和 12 套语言资源通过。临时签名，未公证。 |
| 应用实际启动 | Apple Silicon、macOS 27.3。解压包通过 `--selftest` 和 `--selftest-unified`。启动、面板、设置和被动重开通过，辅助功能与屏幕录制预检均为 false。 |
| 系统登录项只读查询 | 临时路径运行的实际 RC3 返回 `loginItemStatus=notFound`。独立测试应用用启动服务或直接启动、临时或正常 HOME 也未取得可确认的状态。没有证据将其唯一归因于签名或位置，不能推断已开启或关闭。 |
| 模拟登录与更改 | 自有 AppKit 测试程序注入登录事件和模拟系统接口，核对安静启动、手动重开、单次注册、关闭被拒、显式关闭、外部改动、需批准、不可用、旧菜单、未经确认的写入、超时、迟到结果和退出取消。系统设置调用由测试替身捕获，五组检查通过。 |
| 相邻回归 | 第一次编译测试夹具时修正了 Apple 事件事务 ID 的类型。后续一次离线全文口令样本未在 5 秒内观察到规划，原因未确定。用新样本串行复测，全文口令 8 项、进度练习 15 项、菜单操作和 6 个退出场景通过。超期子进程样本保留预期的未确认提示，测试等到模拟进程自行结束。没有放宽原有窗口检查或重放真实任务。 |

初次隔离验证未注册或移除登录项，未打开用户系统设置、注销、重启、覆盖现有安装或修改权限。真实注册、真实登录后启动、系统批准界面、Intel 和 macOS 13 实机均未验。验证注册需要用户明确选择，并在目标安装位置检查系统列表、下次正常登录后的单实例和移除效果。

## 后续安装核对

本机随后已安装整合版 build 47。正常退出旧版并重新打开后，新进程和窗口核对通过。系统登录项列表仅有一条指向 `/Applications/XYZLCU.app` 的记录，hidden 为 false。未实际注销登录，不能据此确认下次启动时的窗口状态。上述安装使用本地应用包，GitHub 通用包另行构建。

## 复测

在项目根目录执行。构建脚本需要一个全新的输出目录。下列测试使用临时窗口，请在可以进行界面测试时运行。

```sh
swift test
python3 -B scripts/verify_bundle_version_test.py
XYZLCU_SIGN_IDENTITY=- bash build.sh
stage="$(mktemp -d /private/tmp/xyzlcu-login-check.XXXXXXXX)"
bash scripts/build_xyzlcu.sh "$stage/out"
python3 -B scripts/test_unified_app.py "$stage/out/XYZLCU-2.0.0-rc.3.zip"
bash scripts/test-codex-exit.sh
```

在已安装本地测试版的机器上，可另用以下命令。先保存文稿并正常退出原实例，避免编辑器测试影响输入。后一个命令打印登录项状态，不注册、不注销。

```sh
app="/Applications/XYZLCU.app"
"$app/Contents/MacOS/XYZLCUAgent" --selftest
logfile="$(mktemp /private/tmp/xyzlcu-login-output.XXXXXXXX)"
open -n -g -W --stdout "$logfile" "$app" --args --selftest-unified
cat "$logfile"
```
