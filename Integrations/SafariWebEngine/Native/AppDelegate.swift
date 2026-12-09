import Cocoa
import SafariServices

@main
@MainActor
struct LabMain {
    static func main() {
        let args = CommandLine.arguments
        // Pure read-only historical lookup. Do not initialize NSApplication,
        // query Safari, open a port, bind a document, or dispatch a message.
        if args.count > 1, args[1] == "--xyzlcu-lab-receipt" {
            guard args.count == 3, LabReceiptRecord.validUUID(args[2]) else {
                print("{\"code\":\"INVALID_RECEIPT_ARGUMENTS\",\"verified\":false}")
                exit(1)
            }
            let (success, receipt) = LabReceiptMirror.lookup(args[2], bundle: .main)
            guard let data = try? JSONSerialization.data(withJSONObject: receipt, options: [.sortedKeys]),
                  let text = String(data: data, encoding: .utf8) else {
                print("{\"code\":\"RECEIPT_ENCODING_FAILED\",\"verified\":false}")
                exit(1)
            }
            print(text)
            exit(success ? 0 : 1)
        }
        guard args.count > 1,
              ["--xyzlcu-lab-command", "--xyzlcu-lab-validate", "--xyzlcu-lab-status", "--xyzlcu-lab-open-settings", "--xyzlcu-lab-probe"].contains(args[1]) else {
            _ = NSApplicationMain(CommandLine.argc, CommandLine.unsafeArgv)
            return
        }

        // Use an explicit command entry point instead of relying on the
        // Storyboard-created delegate or a visible window to start a request.
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            delegate.runCommand(args)
            app.run()
        }
        exit(1)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let extensionID = "com.xyztech.xyzlcu.weblab.Extension"
    private var finished = false

    private var commandMode = false
    private var requestDispatchAttempted = false

    func runCommand(_ args: [String]) {
        commandMode = true
        if args[1] == "--xyzlcu-lab-open-settings" {
            guard args.count == 2 else {
                finish("INVALID_SETTINGS_ARGUMENTS")
                return
            }
            // Explicit, one-time UI setup only; no grant or setting mutation.
            Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    try await SFSafariApplication.showPreferencesForExtension(withIdentifier: self.extensionID)
                    self.finish("SETTINGS_OPEN_REQUEST_COMPLETED", success: true)
                } catch {
                    self.finish("SETTINGS_OPEN_UNAVAILABLE")
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
                self?.finish("SETTINGS_OPEN_OUTCOME_UNCERTAIN")
            }
            return
        }
        if args[1] == "--xyzlcu-lab-status" {
            guard args.count == 2 else {
                finish("INVALID_STATUS_ARGUMENTS")
                return
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                let outcome = await self.readExtensionState()
                self.finishStatus(outcome)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
                self?.finish("STATUS_TIMEOUT")
            }
            return
        }
        if args[1] == "--xyzlcu-lab-probe" {
            guard args.count == 3, args[2].utf8.count == 36, UUID(uuidString: args[2]) != nil else {
                finish("INVALID_PROBE_ARGUMENTS")
                return
            }
            let probeId = args[2]
            Task { @MainActor [weak self] in
                guard let self else { return }
                let outcome = await self.readExtensionState()
                guard !self.finished else { return }
                guard outcome.enabled == true else {
                    self.finish("EXTENSION_DISABLED_OR_UNAVAILABLE")
                    return
                }
                SFSafariApplication.dispatchMessage(withName: "xyzlcu.lab.probe.v1",
                    toExtensionWithIdentifier: self.extensionID,
                    userInfo: ["probeId": probeId]) { @Sendable [weak self] error in
                        let code = error == nil ? "DELIVERY_CALLBACK_ONLY" : "DELIVERY_OUTCOME_UNCERTAIN"
                        DispatchQueue.main.async { self?.finish(code) }
                    }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
                self?.finish("DELIVERY_OUTCOME_UNCERTAIN")
            }
            return
        }
        guard args.count == 3, let request = LabNativeRequest.parse(base64: args[2]) else {
            finish("INVALID_LAB_REQUEST")
            return
        }
        if args[1] == "--xyzlcu-lab-validate" {
            finishRequest(request, outcome: .validated)
            return
        }
        // A successful syntax check is not document authority. The existing
        // port, binding, origin and document checks in Safari are still required.
        Task { @MainActor [weak self] in
            guard let self else { return }
            let outcome = await self.readExtensionState()
            guard !self.finished else { return }
            guard outcome.enabled == true else {
                self.finishRequest(request, outcome: .extensionUnavailable)
                return
            }
            self.requestDispatchAttempted = true
            SFSafariApplication.dispatchMessage(withName: request.operation.messageName,
                toExtensionWithIdentifier: self.extensionID,
                userInfo: ["requestJSON": request.json]) { @Sendable [weak self] error in
                    let outcome: LabNativeRequest.Outcome = error == nil ? .callbackOnly : .callbackError
                    DispatchQueue.main.async { self?.finishRequest(request, outcome: outcome) }
                }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            guard let self else { return }
            let attempted = self.requestDispatchAttempted
            self.finishRequest(request, outcome: attempted ? .deliveryTimeout : .discoveryTimeout)
        }
    }

    private func finishRequest(_ request: LabNativeRequest, outcome: LabNativeRequest.Outcome) {
        guard !finished else { return }
        let receipt = request.receipt(outcome)
        guard let data = try? JSONSerialization.data(withJSONObject: receipt, options: [.sortedKeys]),
              let json = String(data: data, encoding: .utf8) else {
            finish("RECEIPT_ENCODING_FAILED")
            return
        }
        finished = true
        print(json)
        fflush(stdout)
        exit(outcome.success ? 0 : 1)
    }

    private func readExtensionState() async -> SafariStateReadPolicy.Outcome {
        await SafariStateReadPolicy.read(query: {
            let state = try await SFSafariExtensionManager.stateOfSafariExtension(withIdentifier: self.extensionID)
            return state.isEnabled
        }, shouldContinue: { !self.finished })
    }

    private func finishStatus(_ outcome: SafariStateReadPolicy.Outcome) {
        guard !finished else { return }
        finished = true
        let bundle = Bundle.main
        var receipt: [String: Any] = [
            "code": "EXTENSION_STATE",
            "stateReadback": outcome.enabled != nil,
            "enabled": outcome.enabled.map { $0 as Any } ?? NSNull(),
            "stateAttempts": outcome.attempts,
            "verified": false,
            "hostMarketingVersion": bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
            "hostBuildVersion": bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        ]
        if let error = outcome.failure {
            // Stable system diagnostics only; no localized descriptions, URLs,
            // account information or userInfo in the receipt.
            receipt["errorDomain"] = error.domain
            receipt["errorCode"] = error.code
        }
        if let data = try? JSONSerialization.data(withJSONObject: receipt, options: [.sortedKeys]),
           let json = String(data: data, encoding: .utf8) {
            print(json)
        } else {
            print("{\"code\":\"STATUS_ENCODING_FAILED\",\"verified\":false}")
            fflush(stdout)
            exit(1)
        }
        fflush(stdout)
        exit(outcome.enabled != nil ? 0 : 1)
    }

    private func finish(_ code: String, success: Bool = false) {
        guard !finished else { return }
        finished = true
        print("{\"code\":\"\(code)\",\"verified\":false}")
        fflush(stdout)
        exit(success || code == "DELIVERY_CALLBACK_ONLY" ? 0 : 1)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { !commandMode }
}
