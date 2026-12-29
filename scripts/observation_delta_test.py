#!/usr/bin/env python3
"""Offline consumer checks. No daemon, AX, credentials or user data."""
from copy import deepcopy
import unittest

from observation_delta import apply_observation_delta


class ObservationConsumerTests(unittest.TestCase):
    def setUp(self):
        self.base = {"pid": 7, "windowId": 11, "snapshot": "a" * 64,
                     "schema": "xyzlcu-compact-ref-v1", "resourcePartial": False, "truncated": False,
                     "summary": "A\nB\nC", "delta": {"mode": "full"}, "count": 2,
                     "elements": [{"ref": f"#{i}", "title": "Same", "pid": 7, "windowId": 11} for i in (1, 2)]}
        self.patch = {k: v for k, v in self.base.items() if k not in ("summary", "elements")}
        self.patch.update(snapshot="b" * 64, delta={
            "base": self.base["snapshot"], "mode": "patch", "lineCount": 3, "elements": [],
            "lines": [{"at": 0, "remove": 1, "insert": ["中文"]}, {"at": 2, "remove": 1, "insert": ["🎬"]}]})

    def test_two_changes_preserve_middle_and_inputs(self):
        actual = apply_observation_delta(self.base, self.patch)
        self.assertEqual(actual["summary"], "中文\nB\n🎬")
        actual["elements"][0]["title"] = "other"
        actual["delta"]["lines"].clear()
        self.assertEqual(self.base["elements"][0]["title"], "Same")
        self.assertEqual(len(self.patch["delta"]["lines"]), 2)

    def test_reject_bad_base_and_partial(self):
        for data in (None, {}, dict(self.base, snapshot="c" * 64), dict(self.base, windowId=8),
                     dict(self.base, controlsOnly=True), dict(self.base, hintsAvailable=True),
                     dict(self.base, resourcePartial=True), dict(self.base, truncated=True)):
            with self.assertRaises(ValueError):
                apply_observation_delta(data, self.patch)
        for data in (None, {}, dict(self.base, snapshot=None), dict(self.base, count=True),
                     dict(self.base, elements=[{}, {}]), dict(self.base, resourcePartial=True)):
            with self.assertRaises(ValueError):
                apply_observation_delta(None, data)

    def test_reject_overlapping_out_of_range_and_malformed_changes(self):
        for change in (None, {}, {"at": True}, {"remove": -1}, {"remove": 3}, {"at": 4}, {"insert": {}},
                       {"insert": [1]}, {"insert": ["line\nbreak"]}, {"insert": ["x"] * 301}):
            bad = deepcopy(self.patch)
            if change:
                bad["delta"]["lines"][0].update(change)
            else:
                bad["delta"]["lines"][0] = change
            with self.assertRaises(ValueError):
                apply_observation_delta(self.base, bad)
        oversized = deepcopy(self.patch)
        oversized["delta"]["lines"] *= 7
        with self.assertRaises(ValueError):
            apply_observation_delta(self.base, oversized)

    def test_guarded_generation_must_be_new_complete_and_consistent(self):
        self.base["guardedRefs"] = self.patch["guardedRefs"] = True
        old = "00000000-0000-4000-8000-000000000001"
        new = "00000000-0000-4000-8000-000000000002"
        for row in self.base["elements"]:
            row["ref"] += "@" + old
        for refs in (None, [], ["#1@" + new], ["#1@x", "#2@y"], ["#1@" + old, "#2@" + new],
                     ["#1@" + old, "#2@" + old], ["#2@" + new, "#1@" + new]):
            self.patch["delta"]["refs"] = refs
            with self.assertRaises(ValueError):
                apply_observation_delta(self.base, self.patch)
        self.patch["delta"]["refs"] = ["#1@" + new, "#2@" + new]
        current = apply_observation_delta(self.base, self.patch)
        self.assertEqual(current["elements"][1]["ref"], "#2@" + new)


if __name__ == "__main__":
    unittest.main()
