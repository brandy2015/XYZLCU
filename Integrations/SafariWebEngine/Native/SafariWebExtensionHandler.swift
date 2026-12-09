import SafariServices

final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        // This browser-to-native path is a read-only identity challenge.
        // It does not handle editing, filesystem commands or website data.
        let bundle = Bundle(for: SafariWebExtensionHandler.self)
        let input = context.inputItems.count == 1
            ? (context.inputItems.first as? NSExtensionItem)?.userInfo?[SFExtensionMessageKey]
            : nil
        let reply = Self.identityReply(input: input, bundle: bundle)
        let item = NSExtensionItem()
        item.userInfo = [SFExtensionMessageKey: reply]
        context.completeRequest(returningItems: [item], completionHandler: nil)
    }

    private static func identityReply(input: Any?, bundle: Bundle) -> [String: Any] {
        guard let request = input as? [String: Any],
              Set(request.keys) == Set(["kind", "version", "requestId"]),
              request["kind"] as? String == "lab-identify",
              request["version"] as? Int == 1,
              let requestId = request["requestId"] as? String,
              requestId.count == 36, UUID(uuidString: requestId) != nil else {
            return ["code": "INVALID_IDENTITY_REQUEST", "verified": false]
        }
        guard let identifier = bundle.bundleIdentifier,
              identifier == "com.xyztech.xyzlcu.weblab.Extension",
              let url = bundle.url(forResource: "manifest", withExtension: "json"),
              let data = try? Data(contentsOf: url), data.count <= 16_384,
              let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let manifestVersion = manifest["version"] as? String,
              let marketing = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String else {
            return ["code": "NATIVE_IDENTITY_UNAVAILABLE", "requestId": requestId, "verified": false]
        }
        return ["code": "LAB_NATIVE_IDENTITY", "version": 1, "requestId": requestId,
                "extensionId": identifier, "manifestVersion": manifestVersion,
                "nativeMarketingVersion": marketing, "nativeBuildVersion": build,
                "verified": false]
    }
}
