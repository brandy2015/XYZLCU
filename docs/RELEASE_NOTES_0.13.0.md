# XYZLCU 0.13.0

Independent background window control, explicit transaction ownership and safer recovery from uncertain AX results.

## Changes

- Named CLI/MCP sessions target separate document windows without global keyboard/mouse fallback. Cooperative per-application transaction gates serialize writes to the same process.
- Scoped native file panels, popup menus, paged native tables, labelled web choices and native sliders use verified accessibility relationships and readback.
- Async AX task receipts record dispatch, provider return, worker identity and uncertainty. Optional explicit scoped async press timeout: 250–10000 ms. Never infer cancellation from timeout or worker exit.
- Screenshot difference baselines retain at most four decoded pixel buffers within 96 MiB per process. Failed output does not commit a new baseline. Live-frame state is synchronized; late callbacks cannot repopulate a stopped or failed holder.
- The bounded 50-client stress suite exercises two owned native processes and four windows; this is not a guarantee of 50 simultaneously running applications or a production SLA.

## Installation (macOS 13 or later)

Download both release assets into one directory. Verify the ZIP before extraction.

    shasum -a 256 -c SHA256SUMS
    unzip xyzlcu-v0.13.0-macos-universal.zip
    cd xyzlcu-v0.13.0-macos-universal
    python3 install_pair.py --from-build .
    export PATH="$HOME/.local/bin:$PATH"
    xyzlcu --client-version
    xyzlcu --version

Expected versions: xyzlcu-client 0.13.0 and xyzlcu 0.13.0. Reconnect existing MCP sessions to load the new binary when idle. Roll back with python3 install_pair.py --rollback from the extracted directory if a complete previous pair exists. No permission changes are implied.

## Limits

The ZIP uses local ad-hoc signatures, not Developer ID notarization. Apple silicon testing and universal binary compilation do not establish Intel runtime compatibility or testing on every supported macOS version. Named sessions are cooperative isolation, not OS security boundaries. Arbitrary drag/drop, all web controls, general hard deadlines, cancellation, the disabled Safari upload confirmation and universal leak/race freedom are not claimed. The pixel cache budget is not a whole-process memory limit. See the [user guide](USER_GUIDE.md) and validation reports.

## 中文更新说明

- 多智能体独立绑定窗口、事务互斥，支持后台原生 AX 操作，不使用全局键鼠回退。
- 新增原生文件面板、菜单、表格分页及选择、自定义网页菜单和滑块语义控制。
- 异步任务状态、工作进程诊断、可配置消息超时、不确定结果确认；消息超时不等于取消。
- 差分截图像素缓存最多四份且总预算 96 MiB，修复截图帧生命周期同步及缩放分配失败路径。
- 保留 macOS 13 最低版本及原安装器格式。校验 SHA256 后安装，空闲时重新连接 MCP，必要时回滚上一完整版本。
- 通用二进制不代表 Intel 真机实测；本版本不承诺任意拖放、所有网页控件、强制取消或 Safari 上传问题已解决。详见[中文操作指南](USER_GUIDE.zh-CN.md)。
