"""Owned native NSTableView test; no input events or foreground activation."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import uuid

def check_table_rows(core, env, fixture, command, row, parsed):
    command("populate-table")
    _, focus = parsed([core, "focus", "start", "--pid", str(fixture["pid"]),
                       "--window-id", str(fixture["windowIDs"][0]), "--no-border"])
    assert focus["available"], focus
    base = [core, "table-rows", "--table-id", "xyzlcu-fixture-table"]
    try:
        _, page = parsed(base + ["--row-offset", "0", "--row-limit", "5"])
        print("TABLE PAGE:", page, flush=True)
        assert page["totalRows"] == 512 and len(page["rows"]) == 5, page
        assert page["rows"][0]["firstCellText"] == "Fixture item 0000", page
        assert page["rows"][0]["visible"], page
        row("native table bounded page exposes exact first cell and visibility")
        _, far = parsed(base + ["--row-offset", "500", "--row-limit", "12"])
        print("FAR PAGE:", far, flush=True)
        assert [r["index"] for r in far["rows"]] == list(range(500, 512)), far
        assert not any(r["visible"] for r in far["rows"]), far
        row("offscreen virtualized rows inspected with bounded provider range")
        before = command("refresh")
        result, denied = parsed(base + ["--select-index", "0", "--expected-cell", "wrong"], allow_failure=True)
        assert result.returncode != 0, denied
        assert command("refresh")["tableSelectedIndices"] == before["tableSelectedIndices"]
        row("mismatched row identity rejected")
        result, denied = parsed(base + ["--select-index", "500", "--expected-cell", "Fixture item 0500"], allow_failure=True)
        assert result.returncode != 0, denied
        assert command("refresh")["tableSelectedIndices"] == before["tableSelectedIndices"]
        row("offscreen selection refused without mutation")
        _, selected = parsed(base + ["--select-index", "2", "--expected-cell", "Fixture item 0002"])
        assert selected["verified"] and selected["selectedCount"] == 1, selected
        actual = command("refresh")
        assert actual["tableSelectedIndices"] == [2] and actual["tableCallbacks"] > before["tableCallbacks"], actual
        assert not actual["everFrontmost"]
        row("native selection readback and actual AppKit callback agree")
        _, scrolled = parsed(base + ["--scroll-fraction", "1"])
        assert scrolled["verified"] and scrolled["selectionUnchanged"], scrolled
        _, bottom = parsed(base + ["--row-offset", "500", "--row-limit", "12"])
        assert bottom["rows"][-1]["visible"] and bottom["rows"][-1]["firstCellText"] == "Fixture item 0511", bottom
        assert command("refresh")["tableSelectedIndices"] == [2]
        row("scoped scrollbar reaches distant rows without changing selection")
        _, selected = parsed(base + ["--select-index", "511", "--expected-cell", "Fixture item 0511"])
        assert selected["verified"] and command("refresh")["tableSelectedIndices"] == [511], selected
        row("distant row selected after provider visibility verified")
        # The row count is unchanged, but index 511 now refers to different text.
        command("reverse-table")
        before = command("refresh")
        result, denied = parsed(base + ["--select-index", "511", "--expected-cell", "Fixture item 0511"], allow_failure=True)
        assert result.returncode != 0, denied
        actual = command("refresh")
        assert actual["tableSelectedIndices"] == before["tableSelectedIndices"] and actual["tableCallbacks"] == before["tableCallbacks"], actual
        _, reordered = parsed(base + ["--row-offset", "511", "--row-limit", "1"])
        assert reordered["totalRows"] == 512 and reordered["rows"][0]["firstCellText"] == "Fixture item 0000", reordered
        row("same-count data reorder rejects stale index and expected text")
        command("reverse-table")
        # Explicitly wrong window cannot resolve the table's identifier.
        _, switched = parsed([core, "focus", "switch", "--window-id", str(fixture["windowIDs"][1])])
        assert switched["available"], switched
        denied, result = parsed(base, allow_failure=True)
        assert denied.returncode != 0, result
        after = command("refresh")
        assert after["tableSelectedIndices"] == actual["tableSelectedIndices"], after
        row("table from another window is refused")

    finally:
        parsed([core, "focus", "stop"], allow_failure=True)


    name = "qa-table-" + uuid.uuid4().hex[:12]
    directory = Path.home() / ".xyzlcu" / "sessions" / name
    named = {k: v for k, v in env.items() if k not in ("XYZLCU_SOCKET", "XYZLCU_SESSION")}
    named["XYZLCU_SESSION"] = name

    def cli(*args):
        result = subprocess.run([str(core), *args], env=named, capture_output=True, text=True, timeout=15)
        assert result.returncode == 0, (args, result.stderr, result.stdout)
        return json.loads(result.stdout)

    def mcp(args, expect_error=False):
        request = {"jsonrpc": "2.0", "id": 1, "method": "tools/call",
                   "params": {"name": "table_rows", "arguments": args}}
        result = subprocess.run([str(core), "mcp"], env=named, input=json.dumps(request)+"\n",
                                capture_output=True, text=True, timeout=15, check=True)
        response = json.loads(result.stdout)["result"]
        assert response["isError"] == expect_error, response
        if not expect_error:
            return json.JSONDecoder().raw_decode(response["content"][0]["text"].lstrip())[0]

    assert not directory.exists()
    try:
        binding = cli("focus", "start", "--window-id", str(fixture["windowIDs"][0]), "--no-border")
        assert binding["available"] and binding["agentSession"] == name, binding
        table = {"table_id": "xyzlcu-fixture-table"}
        top = mcp(table | {"scroll_fraction": 0})
        assert top["verified"] and top["selectionUnchanged"], top
        page = mcp(table | {"row_offset": 0, "row_limit": 5})
        assert page["verified"] and page["rows"][0]["visible"], page
        first = mcp(table | {"row_offset": 0.0, "row_limit": 1.0})
        assert first["verified"] and first["rows"] == page["rows"][:1], first
        row("zero-based MCP page accepts integral JSON numbers with a decimal point")
        before = command("refresh")
        for invalid in ({"row_limit": True}, {"row_limit": 1.5}, {"row_limit": 51}, {"row_offset": -1},
                        {"row_offset": None}, {"select_index": False, "expected_cell": "Fixture item 0000"},
                        {"expected_cell": "Fixture item 0000"}, {"scroll_fraction": True},
                        {"select_index": 0, "expected_cell": "Fixture item 0000\u0000"},
                        {"select_index": 0}, {"scroll_fraction": 2}, {"scroll_fraction": 0, "select_index": 0, "expected_cell": "Fixture item 0000"},
                        {"row_offset": 0, "select_index": 0, "expected_cell": "Fixture item 0000"},
                        {"unknown": True}):
            mcp(table | invalid, expect_error=True)
        actual = command("refresh")
        assert actual["tableSelectedIndices"] == before["tableSelectedIndices"] and actual["tableCallbacks"] == before["tableCallbacks"], actual
        row("named MCP rejects malformed and mixed actions without changing selection")
        selection = mcp(table | {"select_index": 0, "expected_cell": "Fixture item 0000"})
        assert selection["verified"] and command("refresh")["tableSelectedIndices"] == [0], selection
        assert not command("refresh")["everFrontmost"]
        row("named MCP scroll, page and exact visible selection match independent AppKit state")
    finally:
        cli("focus", "stop")
        if directory.is_dir() and not directory.is_symlink() and not (directory / "lock.json").exists():
            shutil.rmtree(directory)
