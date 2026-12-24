# XYZLCU 统一候选版本清单 / Release candidate baseline

核查日期 / As of: 2026-12-24. Main is the integrated development baseline. Published releases and local installations are separate states. 候选历史整理及后续 RC6 修复均纳入 main，不替换已安装程序或重新打标签。

## Core CLI / MCP

| Version | State | Source / evidence |
| --- | --- | --- |
| 1.1.0 | **Current latest stable release** (`hyper` speed tier, live frame stream, checked clicks, `xyzlcu live`, 44 MCP tools) | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v1.1.0) |
| 1.0.1 | Readiness UI, 12-language i18n, MCP doctor fix | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v1.0.1) |
| 1.0.0 | First stable release (promoted 0.15.1–0.15.3 line) | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v1.0.0) |
| 0.14.1 | Historical stable release | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.1), [acceptance](validation/RELEASE_0.14.1.md) |
| 0.14.2-rc.1 | Historical untagged candidate; ancestor of main | [afaeecb](https://github.com/brandy2015/XYZLCU/commit/afaeecb1577e48b9847dd4dbfe51522bb2e642c1), [acceptance](validation/RELEASE_0.14.2_RC1.md) |
| 0.14.2-rc.2 | Published pre-release; ancestor of main | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.2), [acceptance](validation/RELEASE_0.14.2_RC2.md) |
| 0.14.2-rc.3 | Published pre-release; ancestor of main | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.3), [acceptance](validation/RELEASE_0.14.2_RC3.md) |
| 0.14.2-rc.4 | Published pre-release; ancestor of main | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.4), [acceptance](validation/RELEASE_0.14.2_RC4.md), [mixed checks](validation/RELEASE_0.14.2_RC4_MIXED.md) |
| 0.14.2-rc.5 | Historical published pre-release; ancestor of main | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.5), source ef7205c5b4e4c285f088802f4fc0c6d583182ab1, [integration](validation/MAIN_INTEGRATION_20261208.md), [AX regression](validation/BACKGROUND_WEB_TEXT_RC5_20261209.md) |
| 0.14.2-rc.6 | Historical published pre-release; ancestor of main | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.6), source d60faa48b84a6c496349414b9abfebe1b1d3b8b8, [source acceptance](validation/RELEASE_0.14.2_RC6.md), [distribution verification](validation/RELEASE_0.14.2_RC6_DISTRIBUTION.md) |
| 0.14.2-rc.7 | Previous published pre-release; ancestor of main | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.7), [scheduler acceptance](validation/RELEASE_0.14.2_RC7.md); published 2026-12-09T09:04:01Z; source 82a6e76, downloaded archive verified |
| 0.14.2-rc.8 | Historical integrated UI source candidate, not published | [UI acceptance](validation/UI_REFRESH_20261209.md), [candidate notes](RELEASE_NOTES_0.14.2_RC8.md); 181 XCTest, 20 actual native focus checks and universal Release |
| 0.14.2-rc.9 | Current published opt-in pre-release | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.2-rc.9), [integrated and distribution acceptance](validation/UNIFIED_RC9_20261209.md); exact tag b880300; stable gates remain open |
| 0.14.3 | Previous published opt-in pre-release | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.14.3), [acceptance](validation/RELEASE_0.14.3.md) |
| 0.15.0 | Published opt-in development preview, development branch | [Release](https://github.com/brandy2015/XYZLCU/releases/tag/v0.15.0), [actual distribution verification](validation/RELEASE_0.15.0_20261215.md); stable gates remain open |
| 0.15.1-dev.1 | Unpublished development continuation on `dev/0.15.0-agent-identity` | [Control-center notes](validation/AGENT_CONTROL_CENTER_0.15.1_DEV1.md); not a release, tag, or production Agent |
| 0.15.3-dev.1 | Unpublished breakthrough continuation on `cursor/breakthrough-upgrade-0.15.3-938f` | [Breakthrough notes](BREAKTHROUGH_UPGRADE_0.15.3.md); not a release, tag, or production install |

RC5 was published at 2026-12-09T04:55:57Z. The audited main baseline 41da2a8f99dd791f9d1aec690882cc9ce804efbe includes the tagged core and subsequent Lab commits. At that historical baseline, core Sources, Package.swift, Tests, build.sh and scripts/install_pair.py matched the RC5 tag. The RC6 baseline was separately versioned and published at 2026-12-09T06:02:34Z. The RC5 and RC6 archives and tags are unchanged. Do not relabel the existing release artifact as a later main build.

M4 local development branch `codex/m4-ax-verification-20261209` extends the unpublished RC8 source without publishing or installing a candidate. The named text and ownership diagnostics are verified in owned native fixtures, but both WebKit multiline gates fail. [Local evidence](validation/M4_AX_VERIFICATION_20261209.md).

M4 local scoped press capability patch: 192 XCTest, native Debug/Release 9/9 each, bounded press/deep 8/8 and 9/9. Actual Safari toolbar read-only capability proves no advertised AXPress in that sample; not a Safari press fix or core release. [Evidence](validation/M4_AX_PRESS_CAPABILITY_20261209.md).

## Independent Safari Web Engine Lab

| Manifest version | State | Evidence |
| --- | --- | --- |
| 0.1.0 | Historical prototype | [Original lab](validation/SAFARI_WEB_ENGINE_LAB.md) |
| 0.1.1 | Historical independent verification candidate | [0.1.1](validation/SAFARI_WEB_ENGINE_0.1.1_20261209.md) |
| 0.1.2 | Historical native version checkpoint | [0.1.2](validation/SAFARI_WEB_ENGINE_0.1.2_20261209.md) |
| 0.1.3 / native 1.1.3 | Historical independent checkpoint | [0.1.3](validation/SAFARI_WEB_ENGINE_0.1.3_20261209.md), [main acceptance](validation/MAIN_INTEGRATION_20261209.md) |
| 0.1.4 / native 1.1.4 | Prior signed development candidate with actual Safari evidence | [Transport diagnostics and exact multiline evidence](validation/SAFARI_WEB_ENGINE_0.1.4_20261209.md) |
| 0.1.5 / native 1.1.5 | Current unsigned UI candidate | [64 actual packaged WebKit UI checks and screenshots](validation/UI_REFRESH_20261209.md); real Safari pending |
| 0.1.6 / native 1.1.6 | Local M4 unsigned receipt lifecycle branch, not main or installed | [40 routing, 9 policy, 15 real WebKit database/reload, 32 existing WebKit, 72 UI checks](validation/SAFARI_WEB_ENGINE_0.1.6_M4_RECEIPTS_20261209.md); actual Safari extension-origin lifecycle pending |
| 0.1.7 / native 1.1.7 | Local M4 unsigned binding lifecycle candidate | [Actual validation](validation/SAFARI_WEB_ENGINE_0.1.7_M4_BINDING_20261209.md); 9/9 binding, 34/34 owned DOM, 74/74 UI; live Safari pending |
| 0.1.8 / native 1.1.8 | Local M4 unsigned native contract candidate | [Actual validation](validation/SAFARI_WEB_ENGINE_0.1.8_M4_NATIVE_CONTRACT_20261209.md); 43/43 contract, 224 aggregate checks; live Safari pending |
| 0.1.9 / native 1.1.9 | Local M4 optional native receipt mirror candidate; default unsigned; explicit signed Debug mirror built | [254 checks](validation/SAFARI_WEB_ENGINE_0.1.9_M4_RECEIPT_MIRROR_20261209.md), [signed host group access](validation/SAFARI_WEB_ENGINE_0.1.9_M4_SIGNED_MIRROR_20261209.md); 2 registered versions; live identity/binding and extension publication pending |
| 0.1.10 / native 1.1.10 | Unified unsigned candidate | [Integrated validation](validation/UNIFIED_RC9_20261209.md); live Safari pending |

The Lab is opt-in and limited to explicitly authorized owned loopback fixtures. It is not bundled with the RC5 CLI release ZIP. A signed development build, a state query, and a live browser transaction are separate evidence. Existing production-site and permission boundaries remain unchanged.

## Historical RC5 baseline validation on M6-2

- GitHub release inventory and all eight fetched release tags checked; every tag is an ancestor of main. The RC1 source commit is also an ancestor.
- Downloaded the RC5 universal ZIP and SHA256SUMS; checksum matched. Archive SHA-256: 9735f0097b6e1f5caaaf9a174d1528a83676848db6a5cfed9bedeadd274fbde0. Both binaries contain arm64 and x86_64 and pass strict signature validation; installer matches main source. Ad-hoc signature validation is not notarization.
- Rebuilt the audited main source from a separate Git archive using the existing build script, without system installation. Both binaries contain both architectures, pass strict ad-hoc verification, and report 0.14.2-rc.5. The isolated core selftest reports 110 checks, including 13 screenshot regression checks, and ok:true.
- The immediately preceding main acceptance on identical core and Lab source passed 175 XCTest, 8 state-policy checks, 21 mock routing checks, 27 owned WebKit checks, and an unsigned Lab 0.1.3/native 1.1.3 build. See [main integration](validation/MAIN_INTEGRATION_20261209.md). Those are previous results, not newly rerun GUI tests.
- New read-only baseline verifier checks committed C/Swift version agreement, local release-tag ancestry, Lab manifest version, and equality of core release inputs with the matching tag. It passes the current baseline and rejects the old RC4 ref when RC5 is present.

## RC6 validation

See the [RC6 evidence report](validation/RELEASE_0.14.2_RC6.md) for actual new build, unit, native ListView and transport results. The required ColumnView attempt failed coverage rather than claiming a pass. RC6 has subsequently been published as a pre-release; [distribution verification](validation/RELEASE_0.14.2_RC6_DISTRIBUTION.md) covers the re-downloaded package, 10 archive rejection cases and isolated installer regression. All nine fetched release tags are retained; stable 0.14.1 and independent Lab 0.1.3 remain unchanged.

## RC7 source validation

See the [RC7 acceptance report](validation/RELEASE_0.14.2_RC7.md). The checked source retains schema 1, the existing scheduler admission and recovery policy, and the same independent Safari Lab. Native scheduler Debug/Release checks each passed 38/38; stable gates below remain open.

## Safari Lab 0.1.4 validation

RC7 AXValue and AXSelectedText multiline failures reproduced on M6-2. Signed Lab 0.1.4 passed 31 mocked routing, 32 real hidden WebKit and 8 state-policy checks. Four enabled-state reads and one native callback succeeded. Subsequent authorized live acceptance verified the actual Safari nonce, one exact LF multiline write and independent readback on a selected visible owned tab while ChatGPT remained foreground. A subsequent real hidden-tab mutation and decoy isolation passed independent page evidence; the popup later had no connection, binding or receipt, so distinct verifyText was not dispatched. Complete hidden-tab and production-site acceptance remain outstanding. [Evidence](validation/SAFARI_WEB_ENGINE_0.1.4_20261209.md).

## Remaining gates / 未关闭验收

| Area | Status |
| --- | --- |
| Integrated multi-column native file panel | Earlier branch evidence exists; integrated ColumnView and explicit item-open acceptance remain outstanding |
| AX multiline text | Independent RC5 fixture failed both AXValue and AXSelectedText acceptance |
| Safari Lab registration | Earlier 0.1.3 observation: 7/12 enabled, 5/12 unknown; not a complete registration fix |
| Safari live native transport and authorized inactive-tab readback | Selected-tab transport/write/readback verified; hidden-tab independent page write and isolation verified, receipt/connection lifecycle and distinct readback outstanding |
| Real launchd AX, long-duration mixed workload, Intel hardware runtime, notarization | Outstanding for full release acceptance |

## Formal release review / 正式发行复核 — 2026-12-09

HOLD. Current core and published RC7 source match; both GitHub assets were re-downloaded and verified, with 10/10 malformed archive cases rejected. Stable 0.14.1 remains Latest; no new stable tag or asset, no installed upgrade. The native AX multiline failure and hidden-tab receipt/readback gap remain explicit. The owner-supplied M6-1 regression is corroboration, not a new independently run test. See [stable release readiness and publication checklist](validation/STABLE_RELEASE_READINESS_20261209.md).

## UI candidate update / UI 候选更新 — 2026-12-09

Core RC8 and independent Lab 0.1.5 are new source candidates. The scoped UI validation is documented separately; RC7 remains the published pre-release and 0.14.1 remains Latest. Existing stable gate review is historical for RC7; its unresolved areas remain open. Neither UI changes nor screenshot fixtures prove hidden-tab lifecycle repair. [UI evidence](validation/UI_REFRESH_20261209.md).

## Ongoing integration rule / 后续维护

After obtaining the intended refs, run from the repository root:

    python3 -B scripts/verify_candidate_baseline.py

The verifier reads committed Git content and locally available tags; it does not fetch, install, write to a live app, or determine GitHub release publication. Use full history. Independently check remote refs and release metadata before describing a release as published. The matching-tag check prevents silently changing core release inputs while retaining an already-tagged version. New core functionality requires a distinct reviewed candidate version; Lab versions remain independent. Keep original release tags, artifacts and historical evidence intact. Main source integration alone is not release approval.
