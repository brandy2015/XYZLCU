"""Reconstruct XYZLCU focused observation deltas in memory. No IO or dispatch."""
from copy import deepcopy
import re


def _digest(value):
    return isinstance(value, str) and re.fullmatch(r"[0-9a-f]{64}", value)


def _source(value):
    if (not isinstance(value, dict) or value.get("resourcePartial") is not False
            or value.get("truncated") is not False or not _digest(value.get("snapshot"))
            or value.get("schema") != "xyzlcu-compact-ref-v1"
            or any(type(value.get(k)) is not int or value[k] < 1 for k in ("pid", "windowId"))
            or type(value.get("count")) is not int or not 0 <= value["count"] <= 300
            or type(value.get("guardedRefs", False)) is not bool):
        raise ValueError("Complete focused observation required")


def _validate_rows(value):
    summary, rows = value.get("summary"), value.get("elements")
    if (not isinstance(summary, str) or summary.count("\n") >= 300
            or not isinstance(rows, list) or len(rows) != value["count"]):
        raise ValueError("Invalid observation rows")
    generation = None
    for index, item in enumerate(rows, 1):
        if (not isinstance(item, dict) or item.get("pid") != value["pid"]
                or item.get("windowId") != value["windowId"] or not isinstance(item.get("ref"), str)):
            raise ValueError("Element outside the focused observation")
        token = item["ref"]
        if value.get("guardedRefs"):
            match = re.fullmatch(f"#{index}@" + r"([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})", token)
            if not match or generation is not None and generation != match[1]:
                raise ValueError("Inconsistent observation refs")
            generation = match[1]
        elif token != f"#{index}":
            raise ValueError("Unexpected element order")
    return generation


def _apply(items, changes):
    previous = len(items)
    result = list(items)
    for change in reversed(changes):
        if not isinstance(change, dict):
            raise ValueError("Invalid observation hunk")
        at, remove, insert = change.get("at"), change.get("remove"), change.get("insert")
        if (type(at) is not int or type(remove) is not int or not isinstance(insert, list)
                or min(at, remove) < 0 or at + remove > previous or len(insert) > 300
                or not remove and not insert):
            raise ValueError("Invalid observation patch offsets")
        result[at:at + remove] = insert
        previous = at
    return result


def apply_observation_delta(before, response):
    """Keep the returned copy as the next base. Discard it on ValueError.

    Only the current response supplies the metadata and guarded control refs.
    A reconstructed view alone never authorizes a write.
    """
    _source(response)
    delta = response.get("delta")
    if not isinstance(delta, dict):
        raise ValueError("Missing delta")
    if delta.get("mode") == "full":
        _validate_rows(response)
        return deepcopy(response)
    _source(before)
    old_generation = _validate_rows(before)
    if (delta.get("mode") != "patch" or before["snapshot"] != delta.get("base")
            or any(before.get(k) != response.get(k) for k in
                   ("pid", "windowId", "schema", "guardedRefs", "controlsOnly", "hintsAvailable"))
            or type(delta.get("lineCount")) is not int
            or not isinstance(delta.get("lines"), list) or not isinstance(delta.get("elements"), list)
            or len(delta["lines"]) + len(delta["elements"]) > 12):
        raise ValueError("No matching observation baseline")
    lines = _apply(before["summary"].split("\n") if before["summary"] else [], delta["lines"])
    elements = _apply(before["elements"], delta["elements"])
    if (len(lines) != delta["lineCount"] or len(elements) != response["count"]
            or max(len(lines), len(elements)) > 300
            or not all(isinstance(line, str) and "\n" not in line for line in lines)
            or not all(isinstance(element, dict) for element in elements)):
        raise ValueError("Invalid observation patch rows")
    if response.get("guardedRefs"):
        refs = delta.get("refs")
        if not isinstance(refs, list) or len(refs) != len(elements):
            raise ValueError("Fresh refs are missing")
        elements = [dict(item, ref=ref) for item, ref in zip(elements, refs)]
    current = dict(response, summary="\n".join(lines), elements=elements)
    generation = _validate_rows(current)
    if generation is not None and generation == old_generation:
        raise ValueError("Guarded patch reused the previous generation")
    return deepcopy(current)
