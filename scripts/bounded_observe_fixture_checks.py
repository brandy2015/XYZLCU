"""Read-only observation of an owned wide AppKit view."""
import re
import subprocess


def check_bounded_observe(core, env, fixture, command, row, parsed):
    _, binding = parsed([core, "focus", "start", "--window-id",
                         str(fixture["windowIDs"][0]), "--no-border"])
    assert binding["available"], binding
    try:
        base = [core, "observe", "--max", "300", "--snapshot"]
        _, initial = parsed(base)
        assert not initial["resourcePartial"] and initial["snapshot"], initial
        _, repeated = parsed(base + ["--since", initial["snapshot"]])
        # A freshly launched provider may settle its AX tree between reads.
        # Compare two consecutive complete observations; no mutation/retry.
        for _ in range(3):
            if repeated["unchanged"]: break
            assert not repeated["resourcePartial"] and repeated["snapshot"], repeated
            initial = repeated
            _, repeated = parsed(base + ["--since", initial["snapshot"]])
        assert repeated["unchanged"] and "summary" not in repeated, {"first": initial, "second": repeated}
        row("ordinary observation preserves stable snapshot comparison")
        before = command("refresh")["counter"]
        command("populate-wide-observation")
        _, wide = parsed(base)
        assert wide["resourcePartial"] and wide["truncated"] and not wide["unchanged"], wide
        assert "snapshot" not in wide and wide["visited"] <= 5000, wide
        count = len(re.findall(r"Wide fixture \d+", wide["summary"]))
        assert 0 < count <= 256, count
        row("wide native view reports partial bounded observation", reason=f"visible labels={count}; visited={wide['visited']}")
        _, repeated = parsed(base + ["--since", initial["snapshot"]])
        assert repeated["resourcePartial"] and not repeated["unchanged"] and "summary" in repeated
        row("resource-partial observation never claims unchanged snapshot")
        result = subprocess.run([str(core), "ax", "pid:" + str(fixture["pid"]), "--compact", "--focus", "window"],
                                env=env, text=True, capture_output=True, timeout=30)
        assert result.returncode == 0, (result.stdout, result.stderr)
        assert "resourcePartial=true" in result.stdout, result.stdout
        refs = re.findall(r"^\[(\d+)\]", result.stdout, re.MULTILINE)
        assert refs == [str(i) for i in range(1, len(refs)+1)], refs
        assert 0 < len(refs) <= 256, len(refs)
        content = subprocess.run([str(core), "ax", "pid:" + str(fixture["pid"]), "--compact"],
                                 env=env, text=True, capture_output=True, timeout=30)
        assert content.returncode == 0 and "resourcePartial=true" in content.stdout, (content.stdout, content.stderr)
        row("content-first discovery reports bounded incomplete traversal")
        actual = command("refresh")
        assert actual["counter"] == before and not actual["everFrontmost"], actual
        row("compact tree reports partial result and sequential references without mutation")
    finally:
        parsed([core, "focus", "stop"], allow_failure=True)
