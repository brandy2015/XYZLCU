"""Owned AppKit panel acceptance; no actual user files, no global input."""
import base64
import os
import subprocess
from pathlib import Path

# A tiny valid PNG solely for the disposable local test.
PNG = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aP2sAAAAASUVORK5CYII=")


def check_file_panel(core, env, work, fixture, command, state, row, wait_for, parsed):
    required_view = os.environ.get("XYZLCU_QA_FILE_PANEL_VIEW", "any")
    if required_view not in {"any", "column", "outline"}:
        raise ValueError("Expected file-panel view: any, column or outline")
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
                tree = subprocess.run([core, "ax", "--depth", "16"], env=env,
                                      capture_output=True, text=True, timeout=10)
                (Path(work) / "file-panel-ax.txt").write_text(tree.stdout)
                row("fixture open panel ownership", "FAIL", str(before))
                return
            assert before["verified"], before
            row("native file view inspection", reason=str({k: before.get(k) for k in
                ("viewMode", "columns", "selectedNames", "selectedPaths", "selectionState", "confirmEnabled")}))
            if required_view != "any" and before.get("viewMode") != required_view:
                row("requested native file-panel view coverage", "FAIL",
                    f"required {required_view}; observed {before.get('viewMode')}; no selection dispatched")
                return
            if before.get("selectionAttribute") == "AXSelectedChildren":
                check_column_panel(core, directory, image, other, before, command, row, wait_for, parsed)
                return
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
                assert accepted["panelClosed"] and accepted["verified"] and accepted["acceptanceVerified"] is False, accepted
                actual = wait_for(lambda: (s if (s := command("refresh")).get("filePanelOutcome") == "accepted" else None),
                                  "panel acceptance not received")
                assert same_fixture(actual["filePanelAcceptedPaths"]), actual
                row("native fixture accepted exact disposable PNG")
            else:
                _, cancelled = parsed([core, "file-panel", "--cancel"])
                assert cancelled["panelClosed"] and cancelled["cancelled"], cancelled
                row("native fixture cancellation")
        # A fresh empty panel is dismissed via the explicit cancel route.
        # Independently verify the AppKit response, not just AX detachment.
        command("open-file-panel")
        wait_for(lambda: command("refresh").get("filePanelVisible"), "cancellation panel did not open")
        _, cancelled = parsed([core, "file-panel", "--cancel"])
        assert cancelled["panelClosed"] and cancelled["cancelled"] and cancelled["uploadVerified"] is False, cancelled
        actual = wait_for(lambda: s if (s := command("refresh")).get("filePanelOutcome") == "cancelled" else None,
                          "native cancellation callback not received")
        assert actual["filePanelAcceptedPaths"] == [], actual
        row("native cancellation independently confirmed without accepted files")
    finally:
        parsed([core, "focus", "stop"], allow_failure=True)

def check_column_panel(core, directory, image, other, before, command, row, wait_for, parsed):
    """Prove directory chain, selection readback, separate native acceptance,
    and the real panel's file filter using only private fixture files."""
    def same(paths, file=image):
        return isinstance(paths, list) and len(paths) == 1 and Path(paths[0]).resolve() == file.resolve()

    def accepted(file=image):
        actual = wait_for(lambda: s if (s := command("refresh")).get("filePanelOutcome") == "accepted" else None,
                          "native item acceptance not received")
        assert same(actual["filePanelAcceptedPaths"], file), actual
        assert actual["filePanelSelectionCallbacks"] > 0, actual
        return actual

    row("owned column layout inspection", "PASS", str({"location": before["location"], "selection": before["selectionState"]}))
    assert before["selectionState"] == "empty", before
    _, selected = parsed([core, "file-panel", "--select-path", str(image)])
    assert same(selected["selectedPaths"]) and selected["verified"], selected
    actual = command("refresh")
    assert actual["filePanelOutcome"] == "open", actual
    row("exact column selection readback (not acceptance)", "PASS", str({"providerStatus": selected.get("providerStatus"), "confirmEnabled": selected["confirmEnabled"], "callbacks": actual["filePanelSelectionCallbacks"]}))
    for flag in ("--select-path", "--row-select-path", "--confirm-path", "--open-path"):
        result, refusal = parsed([core, "file-panel", flag, str(other)], allow_failure=True)
        assert result.returncode != 0 and refusal.get("ok") is False, refusal
        _, readback = parsed([core, "file-panel"])
        assert same(readback["selectedPaths"]), readback
        assert command("refresh")["filePanelOutcome"] == "open"
        row("different selected file refused: " + flag)
    if not selected["confirmEnabled"]:
        result, refusal = parsed([core, "file-panel", "--confirm-path", str(image)], allow_failure=True)
        assert result.returncode != 0 and refusal.get("ok") is False, refusal
        row("disabled confirmation refused")
    _, receipt = parsed([core, "file-panel", "--open-path", str(image)])
    assert receipt["verified"] and receipt["panelClosed"] and receipt["uploadVerified"] is False and receipt["acceptanceVerified"] is False, receipt
    actual = accepted()
    row("native column acceptance callback matches exact PNG", "PASS", str({"providerStatus": receipt["providerStatus"], "acceptedPaths": actual["filePanelAcceptedPaths"], "callbacks": actual["filePanelSelectionCallbacks"]}))
    # Reopen a fresh private sheet for negative tests. The provider, not a
    # simulated button state, must reject the TXT excluded by allowedContentTypes.
    command("open-file-panel")
    wait_for(lambda: command("refresh").get("filePanelVisible"), "second fixture panel did not open")
    _, initial = parsed([core, "file-panel"])
    assert initial["selectionState"] == "empty", initial
    for invalid in (directory, directory / "missing.png"):
        result, refusal = parsed([core, "file-panel", "--open-path", str(invalid)], allow_failure=True)
        assert result.returncode != 0 and refusal.get("ok") is False, refusal
        assert command("refresh")["filePanelOutcome"] == "open"
        row("invalid native path refused: " + invalid.name)
    invalid = directory / "not-image.txt"
    result, refusal = parsed([core, "file-panel", "--open-path", str(invalid)], allow_failure=True)
    assert result.returncode != 0 and refusal.get("ok") is False, refusal
    actual = command("refresh")
    assert actual["filePanelOutcome"] == "open" and actual["filePanelAcceptedPaths"] == [], actual
    _, readback = parsed([core, "file-panel"])
    assert readback["verified"] and command("refresh")["filePanelOutcome"] == "open", readback
    # Some AppKit providers report an enabled button after the attempted
    # action even though their actual open callback rejects the file.
    # The callback (no accepted URL and sheet still open) is the oracle,
    # not AXEnabled. Never follow a failed open with a confirmation.
    row("native file-type filter still rejects TXT", "PASS", str({"acceptedPaths": actual["filePanelAcceptedPaths"], "confirmEnabled": readback["confirmEnabled"]}))
    _, cancelled = parsed([core, "file-panel", "--cancel"])
    assert cancelled["panelClosed"] and cancelled["cancelled"]
    assert command("refresh")["filePanelOutcome"] == "cancelled"
    row("native column panel cancelled without acceptance")
    command("open-file-panel")
    wait_for(lambda: command("refresh").get("filePanelVisible"), "third fixture panel did not open")
    _, initial = parsed([core, "file-panel"])
    assert initial["selectionState"] == "empty", initial
    _, receipt = parsed([core, "file-panel", "--open-path", str(other)])
    assert receipt["panelClosed"] and not receipt["uploadVerified"], receipt
    accepted(other)
    row("native column open from empty selection receives exact second PNG")
