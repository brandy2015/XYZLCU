# XYZLCU 0.14.2-rc.8 — UI preview candidate

macOS 13+, universal arm64/x86_64. Development candidate only, not a formal stable release.

- Redesign the nonactivating focus outline: violet/cyan accents, neutral contrast underlay and less hurried animation. Keep transparent interior, occlusion and session isolation.
- Respect reduced motion and increased contrast. No new input or window authority.
- The independently built Safari Lab 0.1.5/native 1.1.5 adds a responsive diagnostic popup and bilingual host, with exact JSON response and original permission scope preserved. The Lab is not included in the CLI universal ZIP.
- Actual scoped validation: 181 XCTest, 20 native focus checks, 110 core selftests, 68 structured assertions, 25 transport checks, 64 packaged UI checks, 31 mock routing, 32 owned WebKit, 8 native state-policy checks.
- No claim of a native AX multiline fix or hidden-tab receipt/lifecycle fix, complete stable release acceptance, Intel runtime or notarization. The Lab preview is an unsigned build. See [UI validation](validation/UI_REFRESH_20261209.md).

## 中文更新

优化原生专注描边、窗口视觉对比、动画节奏、独立 Safari 弹窗与双语宿主。支持浅色/深色和窄窗口，完整保留回执与原有安全边界。核心候选不包含独立 Lab。正式版 0.14.1 和已发布 RC7 保持不变；本候选不得作为已发布正式版宣传。
