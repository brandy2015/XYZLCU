"""Owned AppKit panel acceptance; no actual user files, no global input."""
import base64
from pathlib import Path

# A tiny valid PNG solely for the disposable local test.
PNG = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aP2sAAAAASUVORK5CYII=")


def check_file_panel(core, env, work, fixture, command, state, row, wait_for, parsed):
    directory = Path(work) / "panel-files"
    directory.mkdir()
    image = directory / "fixture-only.png"
    image.write_bytes(PNG)
    other = directory / "other-fixture.png"
    other.write_bytes(PNG)
    (directory / "not-image.txt").write_text("fixture only")
    _, focus = parsed([core, "focus", "start", "--pid", str(fixture["pid"]),
                      "--window-id", str(fixture["windowIDs"][0]), "--no-border"])
    assert focus["active"] and focus["windowId"] == fixture["windowIDs"][0], focus
    try:
        for route in ("--select-path", "--row-select-path"):
            command("open-file-panel")
            wait_for(lambda: command("refresh").get("filePanelVisible"), "fixture panel did not open")
            result, before = parsed([core, "file-panel"], allow_failure=True)
            if result.returncode:
                row("fixture open panel ownership", "FAIL", str(before))
                return
            assert before["verified"], before
            row("native file view inspection", reason=str({k: before.get(k) for k in
                ("viewMode", "columns", "selectedNames", "selectedPaths", "selectionState", "confirmEnabled")}))
            if before.get("viewMode") == "column" and route == "--row-select-path":
                denied, refusal = parsed([core, "file-panel", route, str(image)], allow_failure=True)
                assert denied.returncode != 0 and refusal.get("ok") is False, refusal
                assert command("refresh")["filePanelOutcome"] == "open"
                row("column-specific unsupported row setter refuses before acceptance")
                _, cancelled = parsed([core, "file-panel", "--cancel"])
                assert cancelled["panelClosed"] and cancelled["cancelled"], cancelled
                continue
            result, selected = parsed([core, "file-panel", route, str(image)], allow_failure=True)
            observed = command("refresh")
            evidence = {
                "selection": {key: selected.get(key) for key in
                              ("ok", "error", "selectionState", "selectedPaths", "confirmEnabled", "scopedActivity")},
                "panelURLs": observed["filePanelURLs"],
                "callbacks": observed["filePanelSelectionCallbacks"],
                "outcome": observed["filePanelOutcome"],
            }
            def same_fixture(paths):
                # Darwin's /var and /private/var can identify the same file.
                # This is only a fixture assertion, not an authorization check.
                return isinstance(paths, list) and len(paths) == 1 and Path(paths[0]).resolve() == image.resolve()

            success = (result.returncode == 0 and same_fixture(selected.get("selectedPaths")) and
                       same_fixture(observed["filePanelURLs"]) and observed["filePanelSelectionCallbacks"] > 0)
            row("native panel selection via " + route, "PASS" if success else "FAIL", str(evidence))
            assert observed["filePanelOutcome"] == "open", evidence
            # Acceptance uses the exact provider path and remains separate.
            if success and selected.get("confirmEnabled"):
                for option in ("--row-select-path", "--confirm-path"):
                    denied, refusal = parsed([core, "file-panel", option, str(other)], allow_failure=True)
                    assert denied.returncode != 0 and refusal.get("ok") is False, refusal
                    actual = command("refresh")
                    assert actual["filePanelOutcome"] == "open" and same_fixture(actual["filePanelURLs"]), actual
                    row("different file refused without replacing the selected path: " + option)
                _, accepted = parsed([core, "file-panel", "--confirm-path", selected["selectedPaths"][0]])
                assert accepted["panelClosed"] and accepted["verified"], accepted
                actual = wait_for(lambda: (s if (s := command("refresh")).get("filePanelOutcome") == "accepted" else None),
                                  "panel acceptance not received")
                assert same_fixture(actual["filePanelAcceptedPaths"]), actual
                row("native fixture accepted exact disposable PNG")
            else:
                _, cancelled = parsed([core, "file-panel", "--cancel"])
                assert cancelled["panelClosed"] and cancelled["cancelled"], cancelled
                row("native fixture cancellation")
    finally:
        parsed([core, "focus", "stop"], allow_failure=True)
