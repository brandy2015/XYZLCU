"""Bounded observation waits against the background test app only."""
import time
from concurrent.futures import ThreadPoolExecutor

from focus_perf import Client
from observation_delta import apply_observation_delta


def check_wait(core, env, client, peer, cli, command, row, read, unique, reject, counter):
    options = {"delta": True, "guard_refs": True}
    base = read(client, delta=True)
    initial = unique(base, "AXButton", "Fixture counter")
    query = dict(options, since=base["snapshot"], wait_change_ms=180)
    tools = client.rpc("tools/list", {})[0]["tools"]
    schema, = [t["inputSchema"]["properties"] for t in tools if t["name"] == "observe"]
    assert schema["wait_change_ms"] == {"type": "integer", "minimum": 1, "maximum": 2000}
    for invalid in (None, True, False, "20", [], 1.5, -1, 0, 2001):
        reject(client, "observe", dict(query, wait_change_ms=invalid), "wait_change_ms")
    for omit in ("since", "delta"):
        reject(client, "observe", {k: v for k, v in query.items() if k != omit}, "wait_change_ms")
    for wrong in (dict(max=81), dict(hints=True), dict(controls_only=True),
                  dict(guard_refs=False), dict(since="a" * 64)):
        reject(client, "observe", dict(query, **wrong), "OBSERVATION_BASE_REQUIRED")
    reject(peer, "observe", query, "OBSERVATION_BASE_REQUIRED")
    assert client.call("dry_run", {"ref": initial})[0]["rechecked"]
    row("wait requires a complete matching baseline, same producer, options and bounded integer")

    stable, _, _ = client.call("observe", query)
    stats = stable["wait"]
    assert stats["status"] == "elapsed" and stats["requestedMs"] == 180, stats
    assert stats["elapsedMs"] >= 180 and 1 <= stats["samples"] <= 26, stats
    assert stable["unchanged"] and stable["snapshot"] == base["snapshot"]
    rebuilt = apply_observation_delta(base, stable)
    current = unique(rebuilt, "AXButton", "Fixture counter")
    reject(client, "dry_run", {"ref": initial}, "STALE_OBSERVATION")
    assert client.call("dry_run", {"ref": current})[0]["rechecked"]
    row("elapsed wait renewed guarded refs without actions",
        reason=f'{stats["samples"]} samples, {stats["elapsedMs"]} ms')

    def edit():
        time.sleep(0.26)
        return command("delta-edit")

    with ThreadPoolExecutor(max_workers=1) as pool:
        pending = pool.submit(edit)
        changed = client.call("observe", dict(query, wait_change_ms=2000))[0]
        assert pending.result()["text"][0].startswith("Delta")
    stats = changed["wait"]
    assert stats["status"] == "changed" and stats["requestedMs"] == 2000, stats
    assert 1 <= stats["samples"] <= 26 and not changed["unchanged"], stats
    assert changed["snapshot"] != stable["snapshot"]
    view = apply_observation_delta(rebuilt, changed)
    assert "Delta" in view["summary"] and "Delta label" in view["summary"]
    assert client.call("dry_run", {"ref": unique(view, "AXButton", "Delta label")})[0]["rechecked"]
    reject(client, "observe", query, "OBSERVATION_BASE_REQUIRED")
    reject(client, "dry_run", {"ref": current}, "STALE_OBSERVATION")
    row("wait detected a delayed edit and reconstructed the changed button",
        reason=f'{stats["samples"]} samples, {stats["elapsedMs"]} ms')

    direct = cli("observe", "--delta")
    command("delta-restore")
    quick = cli("observe", "--delta", "--since", direct["snapshot"], "--wait-change-ms", "1000")
    assert quick["wait"]["status"] == "changed" and quick["wait"]["samples"] == 1
    restored = apply_observation_delta(direct, quick)
    assert "Owned fixture text" in restored["summary"]
    counter(0)
    row("C client and isolated daemon reported the first changed sample immediately")

    limited = Client(core, dict(env, XYZLCU_COMMAND_TIMEOUT_MS="350"))
    try:
        before = read(limited, delta=True)
        reject(limited, "observe", dict(options, wait_change_ms=2000, since=before["snapshot"]),
               "COMMAND_DEADLINE_EXPIRED")
        after = read(limited, delta=True, since=before["snapshot"])
        assert after["unchanged"] and "wait" not in after
        assert apply_observation_delta(before, after)["summary"] == before["summary"]
        counter(0)
        row("outer command deadline suppressed intermediate samples and preserved the previous baseline")
    finally:
        limited.close()
