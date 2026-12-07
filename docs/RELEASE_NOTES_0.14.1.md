# XYZLCU 0.14.1

macOS 13+, universal arm64/x86_64. This release adds task control and local scheduling reliability.

- Read-only schedule-watch and process-birth diagnostics.
- Safe queued cancellation and explicit metadata archive.
- Local NDJSON multi-batch schedule-serve, plus same-account Unix socket schedule-service and bundled scheduler_client.py.
- Optional deterministic per-PID delay after verified exact AX text replacement.
- Default-install downgrade check for incompatible archived/cancelled metadata.
- 157 unit tests, 293 GUI checks (22 suites), 50 transport/routing checks, 110 selftest and 68 structured assertions passed in final runs. See [acceptance](validation/RELEASE_0.14.1.md).

## Install or upgrade

Download both assets from the same release:

    shasum -a 256 -c SHA256SUMS
    unzip xyzlcu-v0.14.1-macos-universal.zip
    cd xyzlcu-v0.14.1-macos-universal
    python3 install_pair.py --from-build .
    export PATH="$HOME/.local/bin:$PATH"
    xyzlcu --client-version
    xyzlcu --version

Stop existing XYZLCU tasks, daemons and MCP sessions normally before upgrading; reconnect when idle. Both versions must report 0.14.1. Rollback via the new installer requires compatible scheduler metadata. Do not run old and new scheduler writers together.

## Local service

In one terminal run `xyzlcu schedule-service`. In another terminal in the extracted release directory:

    python3 scheduler_client.py status
    python3 scheduler_client.py submit plan.json
    python3 scheduler_client.py stop

Use an existing bound named session and unique batch_id in plan.json; see acceptance for example. A lost reply is uncertain, not retry permission. Status is metadata only. No launchd registration, persistent pending queue or automatic restart. Stop discards waiting batches, not the already-dequeued batch. Use schedule-cancel for eligible pending tasks within the active batch.

## 中文更新

新增只读监控、派发前取消、显式归档、跨批次流式队列和同账户本地 Socket 多客户端服务；新增已确认精确文本写入后的确定性间隔，以及独立服务提交/状态/停止客户端。保留原架构、权限和 macOS 13 最低版本。签名为 ad-hoc，未公证，Intel 真机未验证。未提供反检测绕过、一般点击节奏、系统常驻注册或持久任务队列。
