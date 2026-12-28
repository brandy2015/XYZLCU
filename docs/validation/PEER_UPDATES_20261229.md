# GitHub 同类项目跟进 · 2026-12-29

开发分支 `feat/peer-updates-20261229` 从 `5069c0131126ecc11cdd97030666e9c8c3ab8270` 分出。只改源码和测试，沿用现有工程的版本标识。稳定渠道 v1.1.7 和预发布 v2.0.0-rc.3 均不含本页新增功能。运行测试时直接使用本分支核心，勿混用已安装的常驻进程。

## 取舍

首次核对 GitHub 于 2026-12-28 16:43 UTC。下表按 GitHub 公布的 UTC 日期记录。独立实现，未引入第三方运行库、服务、安装脚本、权限申请或外部模型。版本条目指公开发行说明，另列的提交只说明相应代码变动。

| 项目及原始证据 | 有用的变化 | 本分支取舍 |
| --- | --- | --- |
| [Peekaboo 的快照归属](https://github.com/openclaw/Peekaboo/blob/dc7e3b2329086d95baf5d789b2a87b72838e0589/docs/automation.md) · [v4.11.1，12 月 23 日](https://github.com/openclaw/Peekaboo/releases/tag/v4.11.1) | 区分生成快照的进程，核对实际写入和菜单结果 | 先解决共享编号被下一次观察复用的问题。沿用本机进程和专注会话，不增加远程桥接 |
| [agent-desktop v1.4.1，12 月 9 日](https://github.com/vercel-labs/agent-desktop/releases/tag/v1.4.1) · [12 月 16 日提交](https://github.com/vercel-labs/agent-desktop/commit/400844799c56fc9b83bad451794d69c01fde7dd7) | 输入回读、让观察共用调用方的超时预算 | 紧凑树遍历检查现有命令截止时间。保留一次派发，不自动补发文本尾部 |
| [agent-browser v0.45.1，12 月 15 日](https://github.com/vercel-labs/agent-browser/releases/tag/v0.45.1) | 操作后返回小段快照差异 | 候选为局部 AX 差异，避免浏览器调试通道和页面权限 |
| [DeskDive v0.5.0，12 月 25 日](https://github.com/lymvista/DeskDive/releases/tag/v0.5.0) · [v0.5.2，12 月 26 日](https://github.com/lymvista/DeskDive/releases/tag/v0.5.2) | 单窗口工作流、逐步准入和客户端状态隔离 | 优先处理目标绑定与本地流程校验。继续使用 stdio |
| [Freefall v0.3.2，12 月 26 日](https://github.com/walidboulanouar/freefall/releases/tag/v0.3.2) · [12 月 27 日提交](https://github.com/walidboulanouar/freefall/commit/39a6b9e3597bed476619f4ab58eea4e576398c03) | 补足确认环节，任务清单跳过勾选项 | 继续逐次审核外部窗口计划，避免自动执行文档内的指令 |
| [Opensky v0.9.19，12 月 28 日](https://github.com/saadkamal/opensky/releases/tag/v0.9.19) | 多语言输入及停止语句、目标窗口变化时停止打字 | 使用本机合成文本测试。不开麦、不改变输入法或听写设置 |
| [LCU v0.18.1，12 月 23 日](https://github.com/amontlabs/lcu/releases/tag/v0.18.1) | 调整特定客户端里的工具说明 | 本项目没有相同插层，保持已有 MCP 接口 |

<a id="guarded"></a>
## 1. 只在当前观察中有效的编号

同一专注窗口连续读两次，即使两个摘要完全相同，也可能对应不同的一组控件。开启 `observe --guard-refs` 或 MCP `observe` 的 `guard_refs: true` 后，在同一常驻进程内直接复制 `elements[].ref`。仅在 `refsAvailable=true`、目标明确、没有截断时使用。普通 `observe` 和 `ax --compact` 仍提供传统短编号，每次重新编号都会废止上一批。文本摘要中的方括号序号只供对照。

1. 按 [专注窗口流程](../../AGENTS.md) 检查原会话并绑定自己创建的空白窗口。不要停掉其他客户端的会话。
2. 在当前 MCP 进程调用 `observe`，参数为 `{"guard_refs":true,"max":300}`。选唯一明确的控件。不要手拼、缩短或猜测编号。
3. 按需将该字符串作为 `dry_run` 的 `ref`，核对角色、窗口、位置和标签。预览不授予操作权限。
4. 确认后传给 `act`，选择 `press` 或携带非空 `text` 的 `set_text`。本轮编号只覆盖一次进入目标解析的写操作。操作后重新观察目标的实际状态。出错或超时均不得直接重放。结束时只释放自己创建的会话。

进程内保存当前一批的随机标识、专注会话、窗口、启动时间、通道及标签元数据摘要。校验完整的子角色、标题、描述和标识，不把字段值当成标签。单项标签超过 8192 字节、命令中断、观察被截断或控件访问不完整时不发布新可用编号。切换、重新编号和消费会让旧编号失效。多个客户端若共用同一个守护进程，也会共用最近一批编号。编号没有独立授权能力，无法阻止应用在复核和派发的间隙改变状态。

`STALE_OBSERVATION` 提示编号或会话已变。`ELEMENT_LABEL_CHANGED` 表示完整标签元数据无法匹配。不要改用坐标或删去后缀。普通会话的 `act` 只接受有效参数。带保护的文本写入限制为 AX。命名会话保留原有命令白名单，不新增全局、PID 或剪贴板输入。

### 第一批验收

本机 Apple Silicon，macOS 27.3，Xcode 27.3，Swift 6.4.4。部署目标为 macOS 13。运行前已获测试宿主的辅助功能授权。所有 AX 操作只使用本轮创建的临时 AppKit 窗口。

| 测试 | 结果 |
| --- | --- |
| `swift test --jobs 5` | 基线 599 项，第一批 601 项通过 |
| `--observation` | 15 项通过。两个独立 MCP 进程、相同序号跨轮、剥掉后缀、错误动作类型、同位置第 71 字符变化、原位替换字段、输出限制和 300 个按钮的宽树。计数 0 → 1，中文、表情及组合字符只写入第一窗口，前台和指针起止样本一致 |
| `--focus-reads`、`--bounded-observe`、`--focus` | 依次 10、9、22 项通过，均无跳过 |
| SwiftPM 调试产物直接运行 `scripts/selftest.sh` | 126 项核心检查及 68 项结构化断言通过，随后 doctor 脚本要求 `build/` 内的命令对。这次不计作脚本全通过 |
| 通用构建和重跑 | 两个程序逐一核验 arm64、x86_64 和严格 ad-hoc 签名。`scripts/selftest.sh` 整套通过，含 126 项核心检查、68 项结构化断言及 MCP doctor。通用核心在本机运行 `--observation` 再过 15 项 |

复测时在本分支根目录运行。各测试的窗口都是独立样本。若使用相同机器上的共享状态，先指定临时用户目录和单独的套接字，避免影响日常会话。

```sh
swift test --jobs 5
XYZLCU_ADHOC=1 XYZLCU_SIGN_IDENTITY=- bash build.sh
(
  set -eu
  sandbox_home="$(mktemp -d)"
  export HOME="$sandbox_home" CFFIXED_USER_HOME="$sandbox_home"
  export XYZLCU_SOCKET="$sandbox_home/check.sock" XYZLCU_DAEMON=0 XYZLCU_AUTOSTART=0
  unset XYZLCU_SESSION XYZLCU_LANE XYZLCU_CORE
  bash scripts/selftest.sh
  for suite in observation focus-reads bounded-observe focus; do
    python3 -B scripts/identity_integration_test.py build/xyzlcu-core "--$suite"
  done
  printf 'Inspect disposable test data in %s\n' "$sandbox_home"
)
```

没有在 Intel 真机、macOS 13 设备、生产站点或其他 Mac 上验收。单次读取超时无法中断正在执行的同步 AX 调用。分支未安装、未公证、未发布。恢复可回到原有构建和新会话，不迁移配置或持久化编号。
