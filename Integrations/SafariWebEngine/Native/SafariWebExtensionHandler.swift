import SafariServices

final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        // No command execution, shared filesystem access or private browser data.
        // Native-to-JavaScript commands arrive over the documented native port.
        let item = NSExtensionItem()
        item.userInfo = [SFExtensionMessageKey: ["code": "NO_NATIVE_REQUEST_HANDLER"]]
        context.completeRequest(returningItems: [item], completionHandler: nil)
    }
}
