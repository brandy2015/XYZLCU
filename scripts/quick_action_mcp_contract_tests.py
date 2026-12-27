"""Negative MCP cases for the already bound, zero-count quick action fixture."""


def check_contract(client, common, label, row, check_count):
    """Require argument errors before lookup, never a miss or a dispatch receipt."""
    if common.get("background") is not True or not common.get("pid") or not common.get("window_id"):
        raise ValueError("Expected a pinned background fixture window")
    absent = "xyzlcu-missing-" + label.encode("utf-8").hex()

    def reject(tool, arguments, expected, case):
        result, _, _ = client.rpc("tools/call", {"name": tool, "arguments": arguments})
        messages = [part["text"] for part in result["content"] if part["type"] == "text"]
        if result.get("isError") is not True or not any(expected in text for text in messages):
            raise AssertionError((tool, case, expected, result))

    check_count(0)
    for tool in ("locate", "locate_click"):
        query = dict(common, text=absent, exact=True, ax_only=True)
        if tool == "locate_click":
            # Require an unrelated review digest even if validation regresses.
            query["expect_match"] = "0" * 64
        for override, expected in (
            ({"query": absent}, "either text or query"),
            ({"contains": True}, "ARGUMENT_ERROR"),
            ({"exact": 1}, "Invalid locate boolean"),
            ({"contains": "false"}, "Invalid locate boolean"),
            ({"window_id": 2**32}, "Invalid locate ID"),
            ({"pid": 2**32}, "Invalid locate ID"),
        ):
            reject(tool, dict(query, **override), expected, override)
        wrong_option = {"expect_match": "0" * 64} if tool == "locate" else {"point": True}
        reject(tool, dict(query, **wrong_option), "Unknown locate argument", wrong_option)
        check_count(0)
        row(f"MCP {tool} rejects conflicting options, non-booleans and overflowing IDs")

    # Both coordinates lie outside the owned fixture, including when coerced.
    checked = dict(common, target=absent, x=9999, y=9999)
    for override in (
        {"right": 1}, {"double": "false"},
        {"x": "9999"}, {"y": "9999"},
        {"target": ""}, {"target": "  "},
        {"role": None}, {"role": ["AXButton"]},
    ):
        reject("checked_click", dict(checked, **override), "Invalid checked_click", override)
    reject("checked_click", dict(checked, unknown=True), "Unknown checked_click", "unknown key")
    check_count(0)
    row("MCP checked_click rejects coercion, empty targets, discarded roles and unknown keys")
