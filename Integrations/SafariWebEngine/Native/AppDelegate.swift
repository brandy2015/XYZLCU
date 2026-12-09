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
    private var delivery: SafariDeliveryPolicy?
    private let deliveryBudget: UInt64 = 10_000_000_000
    private var deliveryRequest: LabNativeRequest?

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
        guard args.count == 3, let request = LabNativeRequest.parse(base64: args[2]) else {
            finish("INVALID_LAB_REQUEST")
            return
        }
        if args[1] == "--xyzlcu-lab-validate" {
            finishRequest(request, outcome: .validated)
            return
        }
        // Syntax validation does not authorize a document. The browser still
        // verifies the live port, binding, origin and exact document identity.
        deliveryRequest = request
        let operation: SafariDeliveryPolicy.Operation = request.operation == .replaceText ? .replaceText : .verifyText
        runDelivery(operation: operation, requestId: request.requestID,
                    messageName: request.operation.messageName, userInfo: ["requestJSON": request.json])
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
        do {
            let encoded = try JSONEncoder().encode(receipt)
            guard var object = try JSONSerialization.jsonObject(with: encoded) as? [String: Any] else {
                throw CocoaError(.coderInvalidValue)
            }
            // Keep the native request contract (including the pre-dispatch
            // discovery timeout) and add sanitized monotonic diagnostics.
            let outcome: LabNativeRequest.Outcome
            switch receipt.phase {
            case .stateDisabled, .stateUnavailable: outcome = .extensionUnavailable
            case .stateDeadline: outcome = .discoveryTimeout
            case .callbackSuccess: outcome = .callbackOnly
            case .callbackError: outcome = .callbackError
            case .deliveryDeadline: outcome = .deliveryTimeout
            }
            if let request = deliveryRequest {
                object.merge(request.receipt(outcome)) { _, contract in contract }
            } else {
                object["version"] = 1
                object["stage"] = outcome.stage
                object["callbackReceived"] = outcome.callbackReceived
                object["bindingVerified"] = false
                object["automaticRetry"] = false
            }
            let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
            guard let text = String(data: data, encoding: .utf8) else {
                throw CocoaError(.coderInvalidValue)
            }
            print(text)
        } catch {
            print("{\"code\":\"DELIVERY_RECEIPT_ENCODING_FAILED\",\"verified\":false}")
            fflush(stdout)
            exit(1)
        }
        fflush(stdout)
        exit(receipt.code == "DELIVERY_CALLBACK_ONLY" ? 0 : 1)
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
