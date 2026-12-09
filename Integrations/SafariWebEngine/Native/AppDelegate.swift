import Cocoa
import SafariServices

@main
@MainActor
struct LabMain {
    static func main() {
        let args = CommandLine.arguments
        guard args.count > 1,
              ["--xyzlcu-lab-command", "--xyzlcu-lab-status", "--xyzlcu-lab-open-settings", "--xyzlcu-lab-probe"].contains(args[1]) else {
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
    private var delivery: SafariDeliveryPolicy?
    private let deliveryBudget: UInt64 = 10_000_000_000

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
            runDelivery(operation: .probe, requestId: probeId,
                        messageName: "xyzlcu.lab.probe.v1", userInfo: ["probeId": probeId])
            return
        }
        guard args.count == 3, args[2].utf8.count <= 48_000,
              let data = Data(base64Encoded: args[2]), data.count <= 24_000,
              let requestJSON = String(data: data, encoding: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["version"] as? Int == 1,
              let operation = object["operation"] as? String,
              ["replaceText", "verifyText"].contains(operation),
              let deliveryOperation = SafariDeliveryPolicy.Operation(rawValue: operation),
              let requestId = object["requestId"] as? String,
              requestId.utf8.count == 36, UUID(uuidString: requestId) != nil,
              (operation == "replaceText" || object["value"] == nil),
              let target = object["target"] as? [String: Any],
              let urlText = target["url"] as? String, let url = URLComponents(string: urlText),
              url.scheme == "http", url.host == "127.0.0.1", url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil, let port = url.port, (1024...65535).contains(port),
              url.path.range(of: "^/xyzlcu-lab/[a-f0-9]{32}/index\\.html$", options: .regularExpression) != nil else {
            finish("INVALID_LAB_REQUEST")
            return
        }
        let messageName = operation == "verifyText" ? "xyzlcu.lab.verify.v1" : "xyzlcu.lab.replace.v1"
        runDelivery(operation: deliveryOperation, requestId: requestId,
                    messageName: messageName, userInfo: ["requestJSON": requestJSON])
    }

    private func runDelivery(operation: SafariDeliveryPolicy.Operation, requestId: String,
                             messageName: String, userInfo: [String: String]) {
        guard !finished, delivery == nil else { return }
        let start = DispatchTime.now()
        delivery = SafariDeliveryPolicy(operation: operation, requestId: requestId,
                                        startedAt: start.uptimeNanoseconds, budget: deliveryBudget)
        DispatchQueue.main.asyncAfter(deadline: start + .nanoseconds(Int(deliveryBudget))) { [weak self] in
            guard let self, !self.finished else { return }
            self.delivery?.expire(at: DispatchTime.now().uptimeNanoseconds)
            self.finishDelivery()
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let outcome = await self.readExtensionState()
            guard !self.finished else { return }
            // State discovery is read-only. The command-local policy enforces
            // the absolute deadline and admits at most one provider dispatch.
            guard self.delivery?.admit(outcome, at: DispatchTime.now().uptimeNanoseconds) == true else {
                self.finishDelivery()
                return
            }
            SFSafariApplication.dispatchMessage(withName: messageName,
                toExtensionWithIdentifier: self.extensionID,
                userInfo: userInfo) { @Sendable [weak self] error in
                    // Copy only sanitized domain/code before the actor hop.
                    let failure = error.map { SafariDeliveryFailure($0) }
                    DispatchQueue.main.async {
                        guard let self, !self.finished else { return }
                        self.delivery?.complete(failure, at: DispatchTime.now().uptimeNanoseconds)
                        self.finishDelivery()
                    }
                }
        }
    }

    private func finishDelivery() {
        guard !finished, let receipt = delivery?.receipt else { return }
        finished = true
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        do {
            let data = try encoder.encode(receipt)
            FileHandle.standardOutput.write(data)
            print()
        } catch {
            print("{\"code\":\"DELIVERY_RECEIPT_ENCODING_FAILED\",\"verified\":false}")
            fflush(stdout)
            exit(1)
        }
        fflush(stdout)
        exit(receipt.code == "DELIVERY_CALLBACK_ONLY" ? 0 : 1)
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
