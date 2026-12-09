# XYZLCU 正式发行验收 / Stable release readiness — 2026-12-09

## 发行决定 / Release decision

**HOLD / 暂缓将当前候选提升为正式稳定版。** 这是发行门禁核查记录，不是新版本发布公告。当前正式版为 0.14.1；当前已发布候选为 0.14.2-rc.7；独立 Safari Web Engine Lab 0.1.4 / 原生 1.1.4 仍为开发签名实验模块。没有新标签、没有覆盖发行资产、没有更换已安装工具，也没有改变 GitHub Latest 指向。

The owner requested a new formal release and Markdown documentation. The existing candidate acceptance report explicitly limits RC7 to opt-in pre-release consideration. This checkpoint retains those acceptance criteria rather than silently redefining the release scope. A future formal release requires a distinct version, new acceptance evidence, and verification of the published artifact. Do not relabel RC7's existing assets as a stable version or imply that the separately signed Lab is included in the CLI ZIP.

## 1. 实际核查版本 / Observed versions

| 项目 | 2026-12-09 核查结果 |
| --- | --- |
| 正式发行 / GitHub Latest | [0.14.1](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.1)，非草稿、非预发行 |
| 最新预发行 / Current pre-release | [0.14.2-rc.7](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.7)，非草稿、预发行 |
| RC7 标签对应源码 | 82a6e7687495faf729183d3d7aaebca472e783b2 |
| 本次验收前 main | 2ac9490adc4d9379a973bc37b5710a82a87e48f4 |
| CLI C / Swift 核心版本 | 0.14.2-rc.7，一致 |
| 独立 Safari Lab | 0.1.4 / 原生 1.1.4 |
| 最低 macOS | 13；保持不变 |
| 历史标签祖先校验 | 10/10 |

The previous RC7 core source, tests, package configuration, build script and paired installer are unchanged at this main checkpoint. The read-only baseline verifier checks committed source and local tag ancestry; separate authenticated GitHub release metadata confirms publication.

## 2. 本轮重新下载验收 / Newly repeated distribution checks

在 M6-2 从 GitHub 重新下载 RC7 ZIP 与 SHA256SUMS，不执行发行包中的二进制，不安装。

| 检查 | 结果 |
| --- | --- |
| 两个资产实际字节、大小、GitHub SHA-256 摘要 | 通过 |
| ZIP 外部 SHA-256 及内部文件摘要 | 通过 |
| ZIP 布局、权限、打包 installer/license 与标签源码一致 | 通过 |
| arm64 / x86_64 通用架构 | 通过 |
| 两个二进制严格 ad-hoc 签名和签名标识校验 | 通过 |
| 损坏包反例检查 | 10/10 正确拒绝 |
| 双页夹具合成 HTTP 自检 | 通过；不等同于真实 Safari 验收 |

ZIP: xyzlcu-v0.14.2-rc.7-macos-universal.zip (2,224,005 bytes)
SHA-256: 0a9a76c0d04c3b1b288f3246dedff33907d5bb80f0c5a1398e611e4fa604a431

Strict ad-hoc signature verification is not Developer ID authentication, notarization or Intel hardware execution. Artifact integrity is not functional acceptance.

## 3. 既有实际功能证据 / Prior functional evidence

以下是既有实测结果，而非本轮重新运行的 GUI、单元或调度测试：

- RC6: XCTest 177/177; Debug/Release ListView 15/15 each; required ColumnView gate failed coverage before selection. [RC6 source](RELEASE_0.14.2_RC6.md), [distribution](RELEASE_0.14.2_RC6_DISTRIBUTION.md).
- RC7: XCTest 181/181; Debug/Release native scheduler 38/38 each; core selftest 110/110, structured protocol assertions 68, transport checks 25/25; isolated installer and rollback and metadata backup passed. Schema 1 and explicit recovery unchanged. [RC7 acceptance](RELEASE_0.14.2_RC7.md).
- RC7 AX multiline: M6-2's owned WebKit fixtures reproduced both AXValue and AXSelectedText failures. Exact DOM remained unchanged and no input events were emitted. [Actual RC7 AX evidence](SAFARI_WEB_ENGINE_0.1.4_20261209.md).
- M6-1: owner supplied an additional RC7 regression report on 2026-12-09. It reports matching core/client versions, archive checksum, background recognition, read-only protection and foreground/pointer preservation; AXValue and AXSelectedText both returned error 5, with unchanged independent DOM and zero input/global events. The owner reports the existing XYZShare 1.0.2 App Store Connect build association was normal and review metadata unchanged. **User-reported corroboration; not independently rerun on M6-1 in this release review.**
- Lab 0.1.4: signed development build, routing 31/31, real hidden WKWebView 32/32, state policy 8/8; authorized real Safari selected-visible-tab replacement, matching nonce and independent verifyText passed. [Live evidence](SAFARI_WEB_ENGINE_0.1.4_LIVE_EVIDENCE_20261209.json).
- Real hidden Safari tab: exact LF text, target event counts 1/1, unchanged visible decoy and same native window observed. Later popup showed no connection/binding/receipt; distinct verifyText was not dispatched. Actual page mutation is proven; full transaction acceptance is not. [Hidden evidence](SAFARI_WEB_ENGINE_0.1.4_HIDDEN_EVIDENCE_20261209.json).

## 4. 正式版门禁 / Stable release gates

| 门禁 | 状态 | 关闭条件 |
| --- | --- | --- |
| Core/client source and artifact consistency | PASS | Current RC7 artifact review passed; repeat on the actual future stable binary |
| Core regression, transport, scheduler and isolated installation | Prior RC7 PASS | Rerun against the actual future stable version; do not transfer results across changed binaries |
| Native integrated ColumnView and explicit item-open | OPEN | Observe actual ColumnView, exact selected file and independent destination acceptance, not a ListView substitute or sheet closure |
| Native AX multiline | FAIL | Owned WebKit exact multiline write + independent readback; no original-data change on refused actions |
| Safari native registration/transport lifecycle | PARTIAL | Actual authorized identity and connection state, distinguish restart/disconnect, preserve explicit binding/revocation |
| Safari hidden-tab transaction | PARTIAL | One exact mutation, matching request receipt, distinct read-only verifyText and independent page/decoy evidence; do not replay or renew stale authority |
| Production website compatibility | NOT VERIFIED | Separate explicit authorization and scoped editor/save acceptance; do not claim store metadata or website persistence from loopback evidence |
| Real launchd AX and extended mixed workload | OPEN | Actual permitted AX operations and defined long-duration workloads, report skips/failures separately |
| Intel hardware execution and notarization | OPEN | Actual Intel run and required signing/notarization evidence; universal slices/ad-hoc signatures are not substitutes |

Production-site compatibility is a separate deployment question; the independent loopback Lab is not a general webpage controller. Do not expand permissions or remove security boundaries to close a gate.

## 5. 正式发行实施清单 / Publication checklist

- Close or explicitly review all applicable open gates against the documented release scope. Keep the AX failure and Lab limitation visible; no unsupported promotion.
- For a new core release, update C and Swift version declarations and version-sensitive tests together. Keep minimum OS, locked dependencies, explicit recovery and schema compatibility.
- Rebuild in an isolated checkout; verify both architectures, version, signature, functional tests and install/rollback using disposable prefixes. Avoid modifying installed applications or user data.
- Produce a uniquely versioned universal ZIP with manifest and SHA256SUMS, verify malformed archives, tie release notes to the exact source commit.
- Publish only after acceptance, with a new immutable tag. Redownload both assets, compare digests/signatures/versions, check GitHub release metadata and Latest. Do not overwrite RC7 or change an existing tag.
- Synchronize README.md, README.zh-CN.md, CHANGELOG.md, AGENTS.md, docs/RELEASE_CANDIDATES.md, and the version-specific acceptance and release notes. Distinguish a planned feature, source change, built artifact, tested environment and actual publication.
- No XYZShare build, signature, upload, website edit or App Store Connect submission is part of this review.

## 本次证据 / Current evidence

M6-2 temporary review directory: /tmp/XYZLCU-stable-gate-20261209.LpoEfx.
baseline.json, stable.json, rc7.json, archive-verified.json, archive-negative.log and pair-selftest.log. The prior stable/RC7 tags and artifacts remain intact. Current decision: **not promoted; stable 0.14.1 remains Latest**.
