import SafariServices

final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        // Identity challenge or opt-in terminal receipt metadata publication.
        // No editing commands, arbitrary paths or website text are accepted.
        let bundle = Bundle(for: SafariWebExtensionHandler.self)
        let input = context.inputItems.count == 1
            ? (context.inputItems.first as? NSExtensionItem)?.userInfo?[SFExtensionMessageKey]
            : nil
        let reply: [String: Any]
        if (input as? [String: Any])?["kind"] as? String == "lab-receipt-publish" {
            reply = LabReceiptMirror.publication(input, bundle: bundle,
                                                 manifestVersion: Self.manifestVersion(bundle))
        } else {
            reply = Self.identityReply(input: input, bundle: bundle)
        }
        let item = NSExtensionItem()
        item.userInfo = [SFExtensionMessageKey: reply]
        context.completeRequest(returningItems: [item], completionHandler: nil)
    }

    private static func manifestVersion(_ bundle: Bundle) -> String? {
        guard bundle.bundleIdentifier == "com.xyztech.xyzlcu.weblab.Extension",
              let url = bundle.url(forResource: "manifest", withExtension: "json"),
              let data = try? Data(contentsOf: url), data.count <= 16_384,
              let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return manifest["version"] as? String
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
              let manifestVersion = Self.manifestVersion(bundle),
              let marketing = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String else {
            return ["code": "NATIVE_IDENTITY_UNAVAILABLE", "requestId": requestId, "verified": false]
        }
        return ["code": "LAB_NATIVE_IDENTITY", "version": 1, "requestId": requestId,
                "extensionId": identifier, "manifestVersion": manifestVersion,
                "nativeMarketingVersion": marketing, "nativeBuildVersion": build,
                "receiptMirrorConfigured": LabReceiptMirror.configuredGroup(bundle: bundle) != nil,
                "verified": false]
    }
}
