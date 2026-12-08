import Cocoa
import SafariServices

@main
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let extensionID = "com.xyztech.xyzlcu.weblab.Extension"
    private var finished = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = ProcessInfo.processInfo.arguments
        guard args.count > 1, args[1] == "--xyzlcu-lab-command" else { return }
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApplication.shared.windows.forEach { $0.orderOut(nil) }
        guard args.count == 3, args[2].utf8.count <= 48_000,
              let data = Data(base64Encoded: args[2]), data.count <= 24_000,
              let requestJSON = String(data: data, encoding: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["version"] as? Int == 1, object["operation"] as? String == "replaceText",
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
        SFSafariExtensionManager.getStateOfSafariExtension(withIdentifier: extensionID) { [weak self] state, error in
            DispatchQueue.main.async {
                guard let self, !self.finished else { return }
                guard error == nil, state?.isEnabled == true else {
                    self.finish("EXTENSION_DISABLED_OR_UNAVAILABLE")
                    return
                }
                SFSafariApplication.dispatchMessage(withName: "xyzlcu.lab.replace.v1",
                    toExtensionWithIdentifier: self.extensionID,
                    userInfo: ["requestJSON": requestJSON]) { [weak self] error in
                        DispatchQueue.main.async {
                            self?.finish(error == nil ? "DELIVERY_CALLBACK_ONLY" : "DELIVERY_OUTCOME_UNCERTAIN")
                        }
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in
            self?.finish("DELIVERY_OUTCOME_UNCERTAIN")
        }
    }

    private func finish(_ code: String) {
        guard !finished else { return }
        finished = true
        print("{\"code\":\"\(code)\",\"verified\":false}")
        fflush(stdout)
        NSApplication.shared.terminate(nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
