import Cocoa
import SafariServices

@main
@MainActor
struct LabMain {
    static func main() {
        let args = CommandLine.arguments
        guard args.count > 1,
              ["--xyzlcu-lab-command", "--xyzlcu-lab-status", "--xyzlcu-lab-open-settings"].contains(args[1]) else {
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
                do {
                    let state = try await SFSafariExtensionManager.stateOfSafariExtension(withIdentifier: self.extensionID)
                    self.finishStatus(available: true, enabled: state.isEnabled)
                } catch {
                    self.finishStatus(available: false, enabled: nil, error: error as NSError)
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
                self?.finish("STATUS_TIMEOUT")
            }
            return
        }
        guard args.count == 3, args[2].utf8.count <= 48_000,
              let data = Data(base64Encoded: args[2]), data.count <= 24_000,
              let requestJSON = String(data: data, encoding: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["version"] as? Int == 1,
              let operation = object["operation"] as? String,
              ["replaceText", "verifyText"].contains(operation),
              (operation == "replaceText" || object["value"] == nil),
              let target = object["target"] as? [String: Any],
              let urlText = target["url"] as? String, let url = URLComponents(string: urlText),
              url.scheme == "http", url.host == "127.0.0.1", url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil, let port = url.port, (1024...65535).contains(port),
              url.path.range(of: "^/xyzlcu-lab/[a-f0-9]{32}/index\\.html$", options: .regularExpression) != nil else {
            finish("INVALID_LAB_REQUEST")
            return
        }
        // Explicit command from the containing application; no private API
        // or Safari activation request. Callback acknowledges delivery only.
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let state = try await SFSafariExtensionManager.stateOfSafariExtension(withIdentifier: self.extensionID)
                guard !self.finished else { return }
                guard state.isEnabled else {
                    self.finish("EXTENSION_DISABLED_OR_UNAVAILABLE")
                    return
                }
                let messageName = operation == "verifyText" ? "xyzlcu.lab.verify.v1" : "xyzlcu.lab.replace.v1"
                SFSafariApplication.dispatchMessage(withName: messageName,
                    toExtensionWithIdentifier: self.extensionID,
                    userInfo: ["requestJSON": requestJSON]) { @Sendable [weak self] error in
                        let code = error == nil ? "DELIVERY_CALLBACK_ONLY" : "DELIVERY_OUTCOME_UNCERTAIN"
                        DispatchQueue.main.async {
                            self?.finish(code)
                        }
                    }
            } catch {
                self.finish("EXTENSION_DISABLED_OR_UNAVAILABLE")
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            self?.finish("DELIVERY_OUTCOME_UNCERTAIN")
        }
    }

    private func finishStatus(available: Bool, enabled: Bool?, error: NSError? = nil) {
        guard !finished else { return }
        finished = true
        let bundle = Bundle.main
        var receipt: [String: Any] = [
            "code": "EXTENSION_STATE",
            "stateReadback": available,
            "enabled": enabled.map { $0 as Any } ?? NSNull(),
            "verified": false,
            "hostMarketingVersion": bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "",
            "hostBuildVersion": bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        ]
        if let error {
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
        exit(available ? 0 : 1)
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
