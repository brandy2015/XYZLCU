// Owned integration fixture. Never activates itself and never posts input events.
import AppKit
import WebKit
import UniformTypeIdentifiers

/// Installed only by the observation suite to detect accidental AXValue reads.
final class FixtureValueProbe: NSTextField {
    private(set) var valueReads = 0
    var responses: [String?] = []
    override func accessibilityValue() -> String? {
        valueReads += 1
        if !responses.isEmpty { return responses.removeFirst() }
        return super.accessibilityValue()
    }
}

// Some applications expose the caption of a clickable card as a separate AXStaticText.
final class FixtureCard: NSView {
    var presses = 0
    var onNextRead: (() -> Void)?
    override func accessibilityLabel() -> String? {
        let callback = onNextRead
        onNextRead = nil
        callback?()
        return super.accessibilityLabel()
    }
    override func accessibilityPerformPress() -> Bool {
        presses += 1
        return true
    }
}

final class Fixture: NSObject, NSApplicationDelegate, NSOpenSavePanelDelegate, NSTableViewDataSource, NSTableViewDelegate {
    var fixtureMenu: NSMenu?
    var fixtureScroll: NSScrollView?
    var fixturePopup: NSPopUpButton?
    var popupCallbacks = 0
    var sliders: [NSSlider] = []
    var sliderCallbacks = 0
    var fixtureWeb: WKWebView?
    var webSelection = ""
    var webSelectionCount = 0
    var webToggleCount = 0
    var webDecoyCount = 0
    var webRefreshSerial = 0
    var webNotes = ""
    var webNotesInputCount = 0
    var webNotesDecoy = ""
    var fixtureTable: NSTableView?
    var tableCallbacks = 0
    var tableReversed = false
    func numberOfRows(in tableView: NSTableView) -> Int { 512 }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("row-view")
        let field = (tableView.makeView(withIdentifier: id, owner: self) as? NSTextField) ?? NSTextField(labelWithString: "")
        field.identifier = id
        field.stringValue = String(format: "Fixture item %04d", tableReversed ? 511 - row : row)
        return field
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        tableCallbacks += 1
        publish()
    }

    var windows: [NSWindow] = []
    private var searchOrigin: NSPoint?
    var wideObservationButtons: [NSButton] = []
    var filePanel: NSOpenPanel?
    var slowPressStarted = false
    var slowPressFinished = false
    var interruptedPressStarted = false
    var interruptedPressFinished = false
    var interruptedPressCount = 0

    var filePanelSelectionCallbacks = 0
    var filePanelAcceptedPaths: [String] = []
    var filePanelOutcome = "none"
    func panelSelectionDidChange(_ sender: Any?) {
        filePanelSelectionCallbacks += 1
        publish()
    }

    var fields: [NSTextField] = []
    var cards: [FixtureCard] = []
    var timer: Timer?
    var ownerExit: DispatchSourceProcess?
    var windowGeneration = 1
    var controlGeneration = 1
    var counter = 0
    private var lastMenuTitle = ""
    private var menuKeyMonitor: Any?
    private var menuKeyEvents = 0
    var lastCounterWindowID = 0
    private var counterEffect: String?
    var cardReadCount = 0
    var everFrontmost = false
    var foregroundPIDs: Set<pid_t> = []
    let runID = Bundle.main.object(forInfoDictionaryKey: "XYZLCUTestRunID") as! String
    let directory = URL(fileURLWithPath: Bundle.main.object(forInfoDictionaryKey: "XYZLCUTestDirectory") as! String)
    var lastCommand = ""

    func makeWindow(_ index: Int) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 120 + index * 60, y: 140 + index * 50, width: 420, height: 220),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "XYZLCU Identity Fixture \(index + 1) \(runID)"
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 420, height: 220))
        content.wantsLayer = true
        content.layer?.backgroundColor = (index == 0 ? NSColor.systemBlue : NSColor.systemOrange).cgColor
        let label = NSTextField(labelWithString: "Fixture nonce: \(runID)")
        label.frame = NSRect(x: 18, y: 155, width: 385, height: 36)
        content.addSubview(label)
        let field = NSTextField(string: "Owned fixture text")
        field.frame = NSRect(x: 18, y: 95, width: 385, height: 30)
        field.setAccessibilityIdentifier("xyzlcu-fixture-text-\(index)")
        content.addSubview(field)
        if fields.count > index { fields[index] = field } else { fields.append(field) }
        let button = NSButton(title: "Fixture counter", target: self, action: #selector(countedPress))
        button.frame = NSRect(x: 18, y: 28, width: 180, height: 36)
        button.setAccessibilityIdentifier("xyzlcu-fixture-counter-\(index)")
        content.addSubview(button)
        let card = FixtureCard(frame: NSRect(x: 215, y: 28, width: 170, height: 40))
        card.setAccessibilityElement(true)
        card.setAccessibilityRole(.group)
        card.setAccessibilityLabel("Fixture card")
        let caption = NSTextField(labelWithString: "Open fixture card")
        caption.frame = card.bounds.insetBy(dx: 5, dy: 5)
        card.addSubview(caption)
        card.setAccessibilityChildren([caption])
        content.addSubview(card)
        if cards.count > index { cards[index] = card } else { cards.append(card) }
        if index == 0 {
            let slow = NSButton(title: "Fixture slow press", target: self, action: #selector(slowPress))
            slow.frame = NSRect(x: 18, y: 65, width: 180, height: 28)
            slow.setAccessibilityIdentifier("xyzlcu-fixture-slow")
            content.addSubview(slow)
            let interrupted = NSButton(title: "Fixture interrupted press", target: self, action: #selector(interruptedPress))
            interrupted.frame = NSRect(x: 200, y: 65, width: 200, height: 28)
            interrupted.setAccessibilityIdentifier("xyzlcu-fixture-interrupted")
            content.addSubview(interrupted)
        }
        window.contentView = content
        window.orderFront(nil) // Does not activate or make the application frontmost.
        return window
    }
    @objc func popupChanged() { popupCallbacks += 1; publish() }
    @objc func sliderChanged() { sliderCallbacks += 1; publish() }
    @objc func increment() { counter += 1; publish() }
    @objc func menuEvidence(_ sender: NSMenuItem) {
        lastMenuTitle = sender.title
        if sender.title == "Toggle setting" {
            sender.state = sender.state == .on ? .off : .on
        }
        increment()
        if sender.title == "Delayed setting" { Thread.sleep(forTimeInterval: 0.85) }
    }
    @objc func countedPress(_ sender: NSButton) {
        lastCounterWindowID = sender.window?.windowNumber ?? 0
        let effect = counterEffect
        counterEffect = nil
        if effect == "counter-rename-once" { sender.title = "Counted once" }
        if effect == "counter-expand-once", let content = sender.window?.contentView {
            for index in 0..<20 {
                let button = NSButton(title: "Expanded \(index)", target: self, action: #selector(increment))
                button.frame = NSRect(x: 18 + (index % 4) * 95, y: 10 + (index / 4) * 35, width: 92, height: 26)
                content.addSubview(button)
            }
        }
        increment()
        if effect == "counter-delay-once" { Thread.sleep(forTimeInterval: 0.85) }
    }
    @objc func slowPress() {
        slowPressStarted = true
        publish()
        Thread.sleep(forTimeInterval: 2.0)
        slowPressFinished = true
        publish()
    }

    @objc func interruptedPress() {
        interruptedPressStarted = true
        publish()
        Thread.sleep(forTimeInterval: 4.0)
        interruptedPressCount += 1
        interruptedPressFinished = true
        publish()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let owner = Bundle.main.object(forInfoDictionaryKey: "XYZLCUTestOwnerPID") as? Int32, owner > 1 {
            // LaunchServices starts the fixture. Its parent PID does not identify the test runner.
            let source = DispatchSource.makeProcessSource(identifier: owner, eventMask: .exit, queue: .main)
            source.setEventHandler { NSApp.terminate(nil) }
            source.setRegistrationHandler {
                if kill(owner, 0) == -1 && errno == ESRCH { NSApp.terminate(nil) }
            }
            ownerExit = source
            source.resume()
        }
        NSApp.setActivationPolicy(.accessory)
        windows = [makeWindow(0), makeWindow(1)]
        publish()
        timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in self?.poll() }
    }
    func applicationWillTerminate(_ notification: Notification) {
        if let menuKeyMonitor { NSEvent.removeMonitor(menuKeyMonitor) }
        menuKeyMonitor = nil
    }
    func publish() {
        let state: [String: Any] = ["fixtureSchemaVersion": 1, "runID": runID, "pid": Int(getpid()),
            "bundleID": Bundle.main.bundleIdentifier!, "bundlePath": Bundle.main.bundleURL.path,
            "windowGeneration": windowGeneration, "controlGeneration": controlGeneration, "counter": counter,
            "lastMenuTitle": lastMenuTitle, "menuMarked": fixtureMenu?.item(withTitle: "Toggle setting")?.state == .on,
            "menuKeyEvents": menuKeyEvents,
            "laterMenuKeys": fixtureMenu?.item(withTitle: "Later")?.submenu?.items.prefix(2).map(\.keyEquivalent) ?? [],
            "lastCounterWindowID": lastCounterWindowID,
            "windowIDs": windows.map { $0.windowNumber }, "titles": windows.map { $0.title },
            "windowFrames": windows.map { window -> [CGFloat] in
                guard let main = NSScreen.screens.first else { return [] }
                let f = window.frame
                return [f.minX, main.frame.maxY - f.maxY, f.width, f.height]
            },
            "text": fields.map { $0.stringValue }, "lastCommand": lastCommand,
            "valueReads": (fields.first as? FixtureValueProbe)?.valueReads ?? 0,
            "cardPresses": cards.map { $0.presses },
            "cardReadCount": cardReadCount,
            "slowPressStarted": slowPressStarted, "slowPressFinished": slowPressFinished,
            "interruptedPressStarted": interruptedPressStarted, "interruptedPressFinished": interruptedPressFinished,
            "interruptedPressCount": interruptedPressCount,
            "tableSelectedIndices": fixtureTable.map { Array($0.selectedRowIndexes) } ?? [],
            "tableCallbacks": tableCallbacks,
            "scrollOriginY": fixtureScroll?.contentView.bounds.origin.y ?? 0,
            "popupValue": fixturePopup?.titleOfSelectedItem ?? "", "popupCallbacks": popupCallbacks,
            "sliderValues": sliders.map { $0.doubleValue }, "sliderCallbacks": sliderCallbacks,
            "webSelection": webSelection, "webSelectionCount": webSelectionCount, "webToggleCount": webToggleCount,
            "webDecoyCount": webDecoyCount, "webRefreshSerial": webRefreshSerial,
            "webNotes": webNotes, "webNotesInputCount": webNotesInputCount, "webNotesDecoy": webNotesDecoy,

            "filePanelVisible": filePanel?.isVisible ?? false,
            "filePanelURLs": filePanel?.urls.map { $0.standardizedFileURL.path } ?? [],
            "filePanelSelectionCallbacks": filePanelSelectionCallbacks,
            "filePanelAcceptedPaths": filePanelAcceptedPaths,
            "filePanelOutcome": filePanelOutcome,
            "everFrontmost": everFrontmost, "foregroundPIDs": Array(foregroundPIDs),
            "frontmostPID": NSWorkspace.shared.frontmostApplication.map { Int($0.processIdentifier) } ?? -1]
        if let data = try? JSONSerialization.data(withJSONObject: state, options: [.sortedKeys]) {
            try? data.write(to: directory.appendingPathComponent("state.json"), options: .atomic)
        }
    }
    func poll() {
        if let foreground = NSWorkspace.shared.frontmostApplication?.processIdentifier {
            foregroundPIDs.insert(foreground)
        }
        if NSWorkspace.shared.frontmostApplication?.processIdentifier == getpid(), !everFrontmost {
            everFrontmost = true; publish()
        }
        let path = directory.appendingPathComponent("command.json")
        guard let data = try? Data(contentsOf: path),
              let command = try? JSONSerialization.jsonObject(with: data) as? [String: String],
              command["runID"] == runID, let id = command["id"], id != lastCommand else { return }
        lastCommand = id
        switch command["operation"] {
        case "counter-rename-once", "counter-expand-once", "counter-delay-once":
            counterEffect = command["operation"]
        case "watch-first-read", "pause-first-read":
            let pause = command["operation"] == "pause-first-read"
            cards[0].onNextRead = { [weak self] in
                guard let self else { return }
                self.cardReadCount += 1
                self.publish()
                if pause {
                    let release = self.directory.appendingPathComponent("release-read-\(self.cardReadCount)")
                    let deadline = Date(timeIntervalSinceNow: 2)
                    while !FileManager.default.fileExists(atPath: release.path), Date() < deadline {
                        Thread.sleep(forTimeInterval: 0.005)
                    }
                }
            }
        case "replace-window":
            windows[0].close(); windows[0] = makeWindow(0); windowGeneration += 1; controlGeneration += 1
        case "ocr-lines":
            // Real background window, independent labels and a deliberate
            // column gap. Vision may return each phrase intact or in pieces.
            let view = NSView(frame: NSRect(x: 0, y: 0, width: 420, height: 220))
            view.wantsLayer = true
            view.layer?.backgroundColor = NSColor.white.cgColor
            func label(_ word: String, at x: CGFloat, _ y: CGFloat) {
                let item = NSTextField(labelWithString: word)
                item.font = .systemFont(ofSize: 30, weight: .medium)
                item.textColor = .black
                item.sizeToFit()
                item.setFrameOrigin(NSPoint(x: x, y: y))
                view.addSubview(item)
            }
            label("Save", at: 24, 155)
            label("As", at: 107, 155)
            label("Open", at: 24, 92)
            label("Cancel", at: 266, 92)
            label("Save", at: 24, 28)
            label("As", at: 115, 28)
            windows[0].contentView = view
            windows[0].displayIfNeeded()
            controlGeneration += 1
        case "delta-edit", "delta-restore":
            let edit = command["operation"] == "delta-edit"
            fields[0].stringValue = edit ? "Delta 中文 e\u{301}" : "Owned fixture text"
            let slow = windows[0].contentView?.subviews.compactMap { $0 as? NSButton }
                .first { $0.action == #selector(slowPress) }
            slow?.title = edit ? "Delta label" : "Fixture slow press"
        case "counter-label-escaped", "counter-label-blank":
            let button = windows[0].contentView?.subviews.compactMap { $0 as? NSButton }.first
            button?.title = command["operation"] == "counter-label-blank" ? "  \t " :
                "中文 \"Quote\" \\path\r\n[999] Button\u{2028}\u{202e}demo"
        case "counter-label-a", "counter-label-b", "counter-label-reset":
            let operation = command["operation"]
            let button = windows[0].contentView?.subviews.compactMap { $0 as? NSButton }.first
            button?.title = operation == "counter-label-reset" ? "Fixture counter" :
                String(repeating: "a", count: 70) + (operation == "counter-label-a" ? "A" : "B")
        case "change-value-only":
            fields[0].stringValue = "Hidden field contents"
        case "duplicate-labels", "restore-labels":
            let slow = windows[0].contentView?.subviews.compactMap { $0 as? NSButton }
                .first { $0.action == #selector(slowPress) }
            slow?.title = command["operation"] == "duplicate-labels" ? "Fixture counter" : "Fixture slow press"
        case "script-unstable-value":
            (fields[0] as? FixtureValueProbe)?.responses = [fields[0].stringValue, "short rollback", fields[0].stringValue]
        case "script-missing-value":
            (fields[0] as? FixtureValueProbe)?.responses = [nil]
        case "clear-probe-value":
            fields[0].stringValue = ""
        case "replace-control", "install-value-probe", "install-secure-probe":
            let previous = fields[0]
            let replacement: NSTextField
            switch command["operation"] {
            case "install-value-probe": replacement = FixtureValueProbe(string: previous.stringValue)
            case "install-secure-probe": replacement = NSSecureTextField(string: previous.stringValue)
            default: replacement = NSTextField(string: previous.stringValue)
            }
            replacement.frame = previous.frame
            replacement.setAccessibilityIdentifier("xyzlcu-fixture-text-0")
            previous.removeFromSuperview(); windows[0].contentView?.addSubview(replacement)
            fields[0] = replacement; controlGeneration += 1
        case "search-shift" where searchOrigin == nil:
            let origin = windows[0].frame.origin
            searchOrigin = origin
            windows[0].setFrameOrigin(NSPoint(x: origin.x + 32, y: origin.y + 18))
        case "search-restore":
            if let origin = searchOrigin {
                windows[0].setFrameOrigin(origin)
                searchOrigin = nil
            }
        case "move-first":
            let origin = windows[0].frame.origin
            windows[0].setFrameOrigin(NSPoint(x: origin.x + 32, y: origin.y + 18))
        case "resize-first":
            windows[0].setContentSize(NSSize(width: 455, height: 235))
        case "marker-red", "marker-green":
            let red = command["operation"] == "marker-red"
            let color = NSColor(srgbRed: red ? 1 : 0, green: red ? 0 : 1, blue: 0, alpha: 1)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            windows[0].contentView?.layer?.backgroundColor = color.cgColor
            CATransaction.commit()
            windows[0].displayIfNeeded()
            CATransaction.flush()
        case "populate-wide-observation", "populate-oversized-async-path", "populate-oversized-press-search":
            guard wideObservationButtons.isEmpty, let content = windows[0].contentView else { break }
            windows[0].setContentSize(NSSize(width: 900, height: 650))
            let count = command["operation"] == "populate-oversized-press-search" ? 2100 :
                (command["operation"] == "populate-oversized-async-path" ? 1100 : 300)
            for index in 0..<count {
                let button = NSButton(title: "Wide fixture \(index)", target: self, action: #selector(increment))
                button.frame = NSRect(x: (index % 15) * 60, y: 220 + (index / 15) * 20, width: 58, height: 20)
                button.setAccessibilityIdentifier("xyzlcu-wide-\(index)")
                content.addSubview(button)
                wideObservationButtons.append(button)
            }
        case "populate-press-capability":
            guard let content = windows[0].contentView else { break }
            let disabled = NSButton(title: "Fixture disabled action", target: self, action: #selector(increment))
            disabled.frame = NSRect(x: 18, y: 126, width: 190, height: 28)
            disabled.isEnabled = false
            disabled.setAccessibilityIdentifier("xyzlcu-fixture-disabled-action")
            content.addSubview(disabled)
        case "duplicate-counter":
            guard let content = windows[0].contentView else { break }
            let duplicate = NSButton(title: "Fixture counter", target: self, action: #selector(countedPress))
            duplicate.frame = NSRect(x: 214, y: 126, width: 145, height: 26)
            duplicate.setAccessibilityIdentifier("xyzlcu-fixture-counter-extra")
            content.addSubview(duplicate)
        case "populate-popup":
            guard fixturePopup == nil, let content = windows[0].contentView else { break }
            let popup = NSPopUpButton(frame: NSRect(x: 18, y: 130, width: 250, height: 25), pullsDown: false)
            popup.addItems(withTitles: ["Monthly", "Annual"])
            popup.setAccessibilityLabel("Fixture popup")
            popup.setAccessibilityIdentifier("xyzlcu-fixture-popup")
            popup.target = self
            popup.action = #selector(popupChanged)
            content.addSubview(popup)
            fixturePopup = popup
        case "populate-range":
            guard sliders.isEmpty else { break }
            for (index, window) in windows.enumerated() {
                let slider = NSSlider(value: 25, minValue: 0, maxValue: 100, target: self, action: #selector(sliderChanged))
                slider.frame = NSRect(x: 18, y: 130, width: 250, height: 20)
                slider.setAccessibilityIdentifier("xyzlcu-fixture-slider-\(index)")
                window.contentView?.addSubview(slider)
                sliders.append(slider)
            }
            let disabled = NSSlider(value: 10, minValue: 0, maxValue: 100, target: self, action: #selector(sliderChanged))
            disabled.frame = NSRect(x: 275, y: 130, width: 120, height: 20)
            disabled.setAccessibilityIdentifier("xyzlcu-fixture-disabled-slider")
            disabled.isEnabled = false
            windows[0].contentView?.addSubview(disabled)
            sliders.append(disabled)
        case "populate-web", "populate-web-read":
            guard fixtureWeb == nil else { break }
            let web = WKWebView(frame: NSRect(x: 425, y: 0, width: 450, height: 320))
            fixtureWeb = web
            windows[0].setContentSize(NSSize(width: 890, height: 340))
            windows[0].contentView?.addSubview(web)
            if command["operation"] == "populate-web-read" {
                web.loadHTMLString("""
                <!doctype html><html lang="en"><meta charset="utf-8">
                <button id="load">Load totals</button><button id="slow">No report</button>
                <p id="summary">Ready to test</p><p id="data"></p>
                <p style="margin-top:500px">Below fold</p>
                <textarea id="fixture-notes" hidden></textarea><textarea id="fixture-notes-decoy" hidden></textarea>
                <script>
                window.fixtureState = {selection: "Ready", count: 0, toggles: 0, decoy: 0, notesInput: 0};
                document.querySelector('#load').onclick = function() {
                    fixtureState.count++;
                    document.querySelector('#summary').textContent = 'Monthly downloads';
                    document.querySelector('#data').textContent = '0 pending';
                    setTimeout(() => document.querySelector('#data').textContent = '42 downloads', 180);
                };
                document.querySelector('#slow').onclick = function() { fixtureState.toggles++; };
                </script></html>
                """, baseURL: nil)
                break
            }
            web.loadHTMLString("""
            <!doctype html><html lang="en"><meta charset="UTF-8">
            <body style="font:16px system-ui">
            <h1>Fixture web controls</h1>
            <button id="fixture-plan" aria-controls="fixture-options" aria-expanded="false">Plan: Monthly</button>
            <div id="fixture-options" role="group" aria-label="Plan options" hidden>
              <button id="fixture-monthly">Monthly</button>
              <button id="fixture-annual">Annual</button>
              <button id="fixture-disabled" disabled>Unavailable</button>
            </div>
            <button id="fixture-other">Annual</button>
            <p id="fixture-result" role="status">Monthly</p>
            <textarea id="fixture-notes" aria-label="Fixture notes">Initial fixture note</textarea>
            <textarea id="fixture-notes-decoy" aria-label="Fixture readonly notes" readonly>Preserve this text</textarea>
            <script>
            window.fixtureState = { selection: "Monthly", count: 0, toggles: 0, decoy: 0, notesInput: 0 };
            document.getElementById("fixture-notes").addEventListener("input", () => fixtureState.notesInput++);
            document.getElementById("fixture-other").onclick = () => { fixtureState.decoy++; };
            const trigger = document.getElementById("fixture-plan");
            const options = document.getElementById("fixture-options");
            trigger.onclick = () => {
                options.hidden = !options.hidden;
                trigger.setAttribute("aria-expanded", String(!options.hidden));
                fixtureState.toggles++;
            };
            for (const label of ["Monthly", "Annual"]) {
                document.getElementById("fixture-" + label.toLowerCase()).onclick = () => {
                    fixtureState.selection = label; fixtureState.count++;
                    document.getElementById("fixture-result").textContent = label;
                    trigger.textContent = "Plan: " + label;
                    trigger.setAttribute("aria-expanded", "false");
                    options.hidden = true;
                };
            }
            </script></body></html>
            """, baseURL: nil)
        case "refresh-web":
            if let web = fixtureWeb {
                web.evaluateJavaScript("JSON.stringify({...window.fixtureState, notes: document.getElementById('fixture-notes').value, notesDecoy: document.getElementById('fixture-notes-decoy').value})") { [weak self] value, error in
                    guard let self, error == nil, let raw = value as? String,
                          let data = raw.data(using: .utf8),
                          let state = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
                    self.webSelection = state["selection"] as? String ?? ""
                    self.webSelectionCount = state["count"] as? Int ?? 0
                    self.webToggleCount = state["toggles"] as? Int ?? 0
                    self.webDecoyCount = state["decoy"] as? Int ?? 0
                    self.webNotes = state["notes"] as? String ?? ""
                    self.webNotesInputCount = state["notesInput"] as? Int ?? 0
                    self.webNotesDecoy = state["notesDecoy"] as? String ?? ""
                    self.webRefreshSerial += 1
                    self.publish()
                }
            }
        case "populate-table":
            guard fixtureTable == nil else { break }
            let scroll = NSScrollView(frame: NSRect(x: 425, y: 0, width: 300, height: 300))
            let table = NSTableView(frame: NSRect(x: 0, y: 0, width: 280, height: 300))
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("fixture-name"))
            column.title = "Name"
            column.width = 270
            table.addTableColumn(column)
            table.setAccessibilityIdentifier("xyzlcu-fixture-table")
            table.dataSource = self
            table.delegate = self
            table.rowHeight = 24
            table.allowsMultipleSelection = false
            scroll.documentView = table
            scroll.hasVerticalScroller = true
            fixtureTable = table
            windows[0].setContentSize(NSSize(width: 740, height: 320))
            windows[0].contentView?.addSubview(scroll)
            table.reloadData()
        case "reverse-table":
            tableReversed.toggle()
            fixtureTable?.reloadData()
        case "populate-menu":
            guard fixtureMenu == nil else { break }
            let bar = NSMenu()
            // AppKit reserves the first main-menu item for the application.
            let applicationItem = NSMenuItem(title: "XYZLCU Identity Fixture", action: nil, keyEquivalent: "")
            applicationItem.submenu = NSMenu(title: "XYZLCU Identity Fixture")
            bar.addItem(applicationItem)
            let top = NSMenuItem(title: "Fixture Menu", action: nil, keyEquivalent: "")
            let menu = NSMenu(title: "Fixture Menu")
            menu.autoenablesItems = false
            let item = NSMenuItem(title: "Increment fixture", action: #selector(increment), keyEquivalent: "9")
            item.target = self
            menu.addItem(item)
            top.submenu = menu
            bar.addItem(top)
            NSApp.mainMenu = bar
            fixtureMenu = menu
        case "populate-menu-evidence":
            guard let menu = fixtureMenu, menu.item(withTitle: "Toggle setting") == nil else { break }
            menuKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
                self?.menuKeyEvents += 1
                return event
            }
            for title in ["Open Sample…", "Open Sample", "Toggle setting", "Disabled sample", "Delayed setting"] {
                let disabled = title == "Disabled sample"
                let item = NSMenuItem(title: title, action: #selector(menuEvidence(_:)), keyEquivalent: disabled ? "8" : "")
                item.target = self
                item.isEnabled = !disabled
                menu.addItem(item)
            }
            for shifted in [false, true] {
                let title = shifted ? "Shifted shortcut" : "Plain shortcut"
                let item = NSMenuItem(title: title, action: #selector(menuEvidence(_:)), keyEquivalent: "7")
                item.keyEquivalentModifierMask = shifted ? [.command, .shift] : .command
                item.target = self
                menu.addItem(item)
            }
        case "populate-duplicate-shortcut":
            guard let menu = fixtureMenu else { break }
            let section = NSMenuItem(title: "Later", action: nil, keyEquivalent: "")
            let submenu = NSMenu(title: "Later")
            submenu.autoenablesItems = false
            for key in ["7", "9"] {
                let item = NSMenuItem(title: "Another command \(key)", action: #selector(menuEvidence(_:)), keyEquivalent: key)
                item.target = self
                item.isEnabled = key == "9"
                submenu.addItem(item)
            }
            section.submenu = submenu
            menu.addItem(section)
        case "populate-late-wide-menu":
            guard let submenu = fixtureMenu?.item(withTitle: "Later")?.submenu else { break }
            for i in 0..<2100 {
                let item = NSMenuItem(title: "Later \(i)", action: #selector(menuEvidence(_:)), keyEquivalent: "")
                item.target = self
                submenu.addItem(item)
            }
        case "populate-duplicate-menu":
            guard let menu = fixtureMenu else { break }
            let item = NSMenuItem(title: "Increment fixture", action: #selector(increment), keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        case "populate-wide-menu":
            guard let menu = fixtureMenu else { break }
            for i in 0..<2100 {
                let item = NSMenuItem(title: "Fixture menu item \(i)", action: #selector(increment), keyEquivalent: "")
                item.target = self
                menu.addItem(item)
            }
        case "populate-list":
            // A second, longer AX workload, independent of the ordinary fixture.
            let scroll = NSScrollView(frame: NSRect(x: 425, y: 0, width: 300, height: 300))
            let document = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 144 * 28))
            for i in 0..<144 {
                let button = NSButton(title: "Item \(i + 1)", target: self, action: #selector(increment))
                button.frame = NSRect(x: 0, y: i * 28, width: 260, height: 26)
                document.addSubview(button)
            }
            scroll.documentView = document
            scroll.hasVerticalScroller = true
            fixtureScroll = scroll
            windows[0].setContentSize(NSSize(width: 740, height: 320))
            windows[0].contentView?.addSubview(scroll)
        case "open-file-panel":
            guard filePanel == nil else { break }
            let panel = NSOpenPanel()
            panel.directoryURL = directory.appendingPathComponent("panel-files", isDirectory: true)
            panel.allowedContentTypes = [.png]
            panel.canChooseFiles = true
            panel.canChooseDirectories = false
            panel.allowsMultipleSelection = false
            panel.delegate = self
            filePanelSelectionCallbacks = 0
            filePanelAcceptedPaths = []
            filePanelOutcome = "open"
            filePanel = panel
            panel.beginSheetModal(for: windows[0]) { [weak self, weak panel] response in
                guard let self else { return }
                self.filePanelOutcome = response == .OK ? "accepted" : "cancelled"
                self.filePanelAcceptedPaths = response == .OK ? (panel?.urls.map { $0.standardizedFileURL.path } ?? []) : []
                self.filePanel = nil
                self.publish()
            }
        case "front-first": windows[0].orderFront(nil)
        case "hide-first": windows[0].orderOut(nil)
        case "refresh": break // publish text after an external AX write
        case "quit": publish(); NSApp.terminate(nil); return
        default: break
        }
        publish()
    }
}
let app = NSApplication.shared
let delegate = Fixture()
app.delegate = delegate
app.run()
