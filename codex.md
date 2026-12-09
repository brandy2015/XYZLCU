# XYZLCU — Codex 下一版本开发交接

基线日期：2026-12-09。以仓库 main 的实际最新提交为准；本文记录接手时的已验证基线与尚未完成的任务，不是新版本发布声明。

## 1. 接手前检查

先阅读 [AGENTS.md](AGENTS.md)、[TODO.md](docs/TODO.md)、[RC9 整合验收](docs/validation/UNIFIED_RC9_20261209.md)、[正式发行门禁](docs/validation/STABLE_RELEASE_READINESS_20261209.md)、[Safari Lab README](Integrations/SafariWebEngine/README.md) 和 [RC9 发行说明](docs/RELEASE_NOTES_0.14.2_RC9.md)。

    git status --short --branch
    git fetch origin --prune --tags
    git log -5 --oneline
    git worktree list
    python3 -B scripts/verify_candidate_baseline.py
    xcodebuild -version
    swift --version
    sw_vers

先确认当前工作区、实际工具链和运行任务；如果有未提交修改、远端新提交或活跃会话，先识别归属，不覆盖、不重置、不强制合并。以独立 worktree 进行新候选的构建和测试。独立模块可以并行验证，涉及相同源码、签名、Safari 注册或 GUI 会话的任务串行执行；统一收敛到 main，不另造长期分叉。

## 2. 当前版本与真实状态

| 模块 | 已核实状态 |
| --- | --- |
| 推荐正式稳定版 | 0.14.1；GitHub Latest |
| 最新已发布预发行 | 0.14.2-rc.9；Core/Client 双版本一致 |
| RC9 不可变发行标签对应提交 | b880300c1769ab7987ec39900a8898ec0055c790 |
| 本文编写前 main | 4ba6c1bde2504c8acc217a2d27d91640aeae3abe |
| 独立 Safari Lab | 0.1.10 / native 1.1.10；未签名构建通过，不含在 CLI ZIP |
| 部署目标 | macOS 13+；维持既有 Swift 6 和 C/Swift 双程序构建方式 |
| 原生 AX 多行 | AXValue 5 PASS / 1 SKIP / 1 FAIL；AXSelectedText 6 PASS / 0 SKIP / 1 FAIL |
| 真实 Safari 证据 | 0.1.4 可见标签页完整写入/回读通过；隐藏页实际 DOM 写入与对照页隔离通过，但回执丢失、独立 verifyText 未执行 |
| RC9 GUI | Focus 18 PASS / 1 SKIP / 0 FAIL，描边像素验收因遮挡跳过 |

RC9 安装包：[Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.9) · [ZIP](https://github.com/brandy2015/XYZLCU/releases/download/v0.14.2-rc.9/xyzlcu-v0.14.2-rc.9-macos-universal.zip) · [SHA256SUMS](https://github.com/brandy2015/XYZLCU/releases/download/v0.14.2-rc.9/SHA256SUMS)。

RC9 发行包已重新下载校验，192/192 XCTest、110/110 自检、25/25 传输、38/38 调度、74/74 独立 Lab UI 等通过。不得将旧证据当作新代码的实际测试结果。

## 3. P0 — 先解决功能阻断

### P0-1：Lab 0.1.10 开发签名与真实 Safari 通信

- [ ] 核查实际已安装扩展、现有开发签名身份、目标机器及系统版本，确认使用准确的宿主和扩展版本。
- [ ] 在独立构建目录按 Lab README 生成开发签名构建，严格校验签名、资源、版本和默认权限。
- [ ] 在用户正常授权的自有回环测试页，验证扩展身份、实际原生通信 UUID 回执、显式文档绑定和撤销。
- [ ] 记录浏览器端 UUID 与宿主端请求的一致性、连接或上下文丢失的实测结果。端口对象和原生 callback 不等于送达或 DOM 成功。

入口：Integrations/SafariWebEngine/build-lab.sh、lab-version.py、Native/AppDelegate.swift、Native/SafariDeliveryPolicy.swift、Native/SafariWebExtensionHandler.swift、Extension/background.js、Extension/popup.js。

验收：真实签名构建与实际浏览器身份匹配；明确关联的原生探针回执；绑定准确、可撤销；不自动启用扩展，不强制选举旧注册，不扩大网站权限。

### P0-2：隐藏标签页事务、回执日志与独立读回

- [ ] 使用现有 live-pair-fixture.py 创建两个独立自有文档；确认目标 hidden、对照 visible、相同原生窗口、文档实例及初始状态。
- [ ] 按当前协议使用新 UUID 只派发一次合成多行 replaceText；目标文本须精确保留 Unicode、空行和尾部换行，input/change 各一次，对照页不变。
- [ ] 在 popup 重开、后台上下文重启或原生连接断开等场景，验证已提交终态回执按原请求 UUID 查询，区分历史事实与当前操作权限。
- [ ] 在仍合法有效的绑定下执行独立新 UUID 的 verifyText；若绑定丢失，停止原事务并记录未完成的独立验证，不恢复过期权限，不重放写入。
- [ ] 可选 native mirror 保持默认关闭。只有另行批准其能力及签名配置后才执行真实镜像发布和查询验收；不得保存文本、URL、文档令牌或队列命令到历史回执。
- [ ] 覆盖断开、超时、过期、撤销、重载、重复 UUID、日志容量/失败、晚到回执；不确定结果保留为不确定。

入口：Extension/background.js、Extension/protocol.js、Extension/content.js、Extension/receipt-journal.js、Native/LabNativeRequest.swift、Tests/live-pair-fixture.py、Tests/binding-lifecycle.test.cjs、Tests/receipt-journal.test.cjs、Tests/native-receipt-mirror-checks.py。

验收：两个页面的独立证据、唯一写入、匹配终态回执、独立读取全部通过；连接失效后无恢复旧授权或重复派发。若任一条件缺失，保持该门禁 OPEN。

### P0-3：原生 AXValue / AXSelectedText 多行写入根因

- [ ] 在自有 AppKit 和 WebKit 夹具分别复现 RC9 的两条失败路径，记录真实 AXError 域和值、属性是否可写、控件/窗口/PID 归属、选区、独立 DOM 值、事件计数和前台/指针采样。
- [ ] 保留精确 UTF-16 三次稳定读回、相同值不写入、截止时间及窗口隔离；区分 provider 拒绝与未知结果。
- [ ] 在证据支持时做最小修复；不能修复的平台限制须记录，并继续评估独立扩展方案，不以全局键鼠回退掩盖失败。
- [ ] 对只读、禁用、未知归属、超时、控件替换等反例回归；禁止不确定写入自动重试。

入口：Sources/xyzlcu/NamedAXSelectionReplace.swift、Sources/xyzlcu/main.swift、Sources/xyzlcu/ScopedAXTransaction.swift、Sources/IdentityProof/AXTextReadback.swift、scripts/identity_integration_test.py。

验收：两条独立真实 WebKit 多行测试分别通过；实际 DOM 与预期完全一致，事件证据符合协议，不改变非目标窗口，不产生全局输入事件。不能仅凭 AX 返回成功关闭门禁。

## 4. P1 — 体验、兼容性及正式发行

| 顺序 | 开发重点 | 完成条件 |
| --- | --- | --- |
| P1-1 | UI / 无障碍 | 保留 RC8 描边与 Lab 双语布局；补齐 RC9 遮挡跳过的实际描边像素/几何测试，检查深浅色、窄窗口、高对比度、减少动效和新版真实 Safari 弹窗 |
| P1-2 | ColumnView 文件面板 | 自有 fixture 的实际分栏选择、精确文件 URL、独立目标结果；面板关闭本身不算成功 |
| P1-3 | 调度与后台服务 | 正式路径经授权的 launchd AX、真实混合负载长时测试、取消/超时/恢复、无跨会话错误写入、资源与检查点稳定性 |
| P1-4 | 安装与平台 | macOS 13 最低系统验收、Intel 真机运行、Developer ID/公证评估；隔离安装、升级、回滚和兼容性检查 |
| P1-5 | 正式发行 | 逐项关闭适用正式门禁，生成新唯一版本与标签，验证双架构包、签名、摘要、实际解压安装、发布后重新下载 |

生产 App Store Connect、官网保存和其他网站兼容性属于后续独立验收范围，需明确网站授权与可控测试材料。当前不得修改 XYZShare、审核资料或生产网页来替代测试。

## 5. 回归执行清单

从本次新候选的独立源码目录执行；测试结果应记录机器、实际系统、版本、源码 SHA、PASS/SKIP/FAIL 和证据路径。

    swift test --jobs 4
    ./build.sh
    bash scripts/selftest.sh "$PWD/build/xyzlcu-core"
    python3 -B scripts/transport_deadline_test.py "$PWD/build/xyzlcu-core" "$PWD/build/xyzlcu"
    python3 -B scripts/install_pair_test.py

逐个执行以下真实 GUI 专项，使用自有窗口和独立会话，不同时争夺同一目标：

    for suite in focus named-ax-text press-capability bounded-press-search bounded-deep-search scheduler background-ax-value background-text; do
      python3 -B scripts/identity_integration_test.py "$PWD/build/xyzlcu-core" "--$suite" || break
    done

已知两条多行专项可能失败；应分别记录失败而不是把它们计为通过。其余文件面板、launchd 与长时负载专项先查看仓库现有脚本的帮助和适用门禁，再运行。

    L=Integrations/SafariWebEngine
    node "$L/Tests/background-routing.test.cjs"
    node "$L/Tests/binding-lifecycle.test.cjs"
    node "$L/Tests/receipt-journal.test.cjs"
    python3 -B "$L/Tests/native-request-contract-checks.py"
    python3 -B "$L/Tests/native-receipt-mirror-checks.py"
    python3 -B "$L/Tests/receipt-mirror-config-checks.py"
    python3 -B "$L/Tests/run-receipt-journal-fixture.py"
    python3 -B "$L/Tests/run-webkit-fixture.py"
    python3 -B "$L/Tests/live-pair-fixture.py" --selftest

签名构建、双页 before/after、Swift 6 state/delivery policy 和真实打包 WebKit UI 的完整执行步骤，以 Lab README、RC9 整合验收和 UI_REFRESH_20261209.md 为准。合成测试通过不等于真实 Safari 通过。

## 6. 版本、交付与 Git 规则

- 每一阶段先检查实际现状，再修改相关源码；保持现有命名、架构、最低系统和安全边界。不同机器上的同一模块变更通过明确分支和测试证据合并。
- 不覆盖 RC9 标签或发行资产，不因只改文档而提升运行版本。新核心版本同步 C/Swift 声明和版本敏感测试；Lab 版本独立管理。
- 保留已验证 UI、专注窗口隔离、配对安装、原生请求契约、单调截止、元数据日志、无自动重放及显式恢复机制。
- 不删除现有数据或检查点来强行降级，不修改系统全局权限，不杀死活跃任务，不为通过测试而削弱验证。
- 交付时同步 README.md、README.zh-CN.md、CHANGELOG.md、AGENTS.md、codex.md、docs/TODO.md、docs/RELEASE_CANDIDATES.md、版本说明与验收报告。源码、测试、签名、安装、发布和真机验收分别列状态。
- 所有完成项须有本轮实际证据。未完成项留在清单并标明具体阻断。测试完成后释放自有会话、撤销测试绑定、停止临时服务。
- 仅在适用门禁通过后发布正式版；如仍存在已知缺陷，只能按清楚限定的范围发布预发行，稳定版 0.14.1 不自动覆盖。

## 7. Codex 接续顺序

P0-1 签名及身份 → P0-2 隐藏页回执与独立回读 → P0-3 AX 根因 → P1 UI/兼容性/耐久 → 全量回归及发行。先解决可独立验证的问题，不重复已完成的 RC9 发布工作。每个阶段更新实际证据及本文件任务状态，提交到 Git；没有充分证据的功能不得标记完成。
