# XYZLCU 0.14.0

Bounded accessibility control and standalone multi-agent task scheduling for macOS 13+.

- Bounded AX discovery, observation, menu, popup and scroll searches; incomplete results cannot establish absence.
- Bounded MCP input and daemon transport; cooperative command deadlines and conservative no-replay handling.
- Opt-in process isolation for focused find, value, selector wait and wait-text.
- Local schedule JSON plans for named focus sessions: up to 32 tasks and four worker slots, per-PID FIFO, cross-PID concurrency, priorities 0–9 and explicit dependency DAGs.
- Optional adaptive admission based on CPU sampling and memory pressure notifications, without killing active workers.
- Optional batch_id metadata history, status and explicit interrupted-record recovery. No automatic replay or storage of raw command text.
- Native menu fixture and strict MCP selftest corrected. See [release acceptance](validation/RELEASE_0.14.0.md).

## Installation

Download the ZIP and SHA256SUMS from the matching GitHub Release.

    shasum -a 256 -c SHA256SUMS
    unzip xyzlcu-v0.14.0-macos-universal.zip
    cd xyzlcu-v0.14.0-macos-universal
    python3 install_pair.py --from-build .
    export PATH="$HOME/.local/bin:$PATH"
    xyzlcu --client-version
    xyzlcu --version

Expected: xyzlcu-client 0.14.0 and xyzlcu 0.14.0. Reconnect MCP sessions when idle. Restore the previous pair with python3 install_pair.py --rollback if needed.

## Limits

Ad-hoc signatures, not Developer ID notarization. Apple silicon verified; Intel compiled but not hardware-tested. The scheduler is a standalone bounded batch supervisor, not a resident task service. No hard cancellation of target-side effects, general IPC isolation, automatic task resume, or additional human-interaction pacing/anti-automation evasion. Real OS critical memory-pressure delivery, power-loss durability and long-run resource validation remain outstanding. Preserve existing security and permission boundaries.

## 中文更新

- AX 搜索与观察资源上限、MCP 与传输预算、不确定结果禁止重放。
- 四类专注只读请求独立进程隔离。
- 独立批次调度：同应用 FIFO、跨应用并行、优先级与依赖图、自适应准入。
- 批次元数据历史、状态查询及明确中断恢复，不自动续跑。
- 通用二进制配对安装与回滚，保持 macOS 13 最低版本。签名为 ad-hoc，未公证；Intel 真机尚未验证。
- 常驻任务中心与额外交互节奏优化仍是待开发功能，不承诺规避平台限制。
