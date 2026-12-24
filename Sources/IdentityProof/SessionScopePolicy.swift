import Foundation

/// Optional session-scoped app allowlist and clipboard guard that compose with
/// the existing window lock. An empty allowlist means unrestricted. Named
/// sessions still refuse shared-clipboard routes regardless of this policy.
public enum SessionScopePolicy {
    public static let schema = "xyzlcu-session-scope-v1"
    public static let maxApps = 32

    public struct Scope: Equatable, Sendable {
        public var allowedBundleIds: [String]
        public var clipboardRead: Bool
        public var clipboardWrite: Bool
        public init(allowedBundleIds: [String] = [], clipboardRead: Bool = true, clipboardWrite: Bool = true) {
            self.allowedBundleIds = allowedBundleIds
            self.clipboardRead = clipboardRead
            self.clipboardWrite = clipboardWrite
        }
    }

    public enum Failure: String, Equatable, Error {
        case invalidBundle = "SESSION_SCOPE_INVALID_BUNDLE"
        case tooManyApps = "SESSION_SCOPE_TOO_MANY_APPS"
        case appNotAllowed = "SESSION_SCOPE_APP_DENIED"
        case clipboardDenied = "SESSION_SCOPE_CLIPBOARD_DENIED"
        case namedClipboard = "NAMED_SESSION_CLIPBOARD_DENIED"
    }

    public static func looksLikeBundleId(_ raw: String) -> Bool {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard s.utf8.count >= 3, s.utf8.count <= 255, s.contains(".") else { return false }
        return s.utf8.allSatisfy { b in
            (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A) || (b >= 0x30 && b <= 0x39)
                || b == 0x2E || b == 0x2D || b == 0x5F
        }
    }

    public static func normalize(_ ids: [String]) -> Result<[String], Failure> {
        var out: [String] = []
        var seen = Set<String>()
        for raw in ids {
            let id = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if id.isEmpty { continue }
            guard looksLikeBundleId(id) else { return .failure(.invalidBundle) }
            if seen.insert(id).inserted { out.append(id) }
        }
        if out.count > maxApps { return .failure(.tooManyApps) }
        return .success(out)
    }

    public static func permitsApp(bundleId: String?, scope: Scope) -> Bool {
        guard !scope.allowedBundleIds.isEmpty else { return true }
        guard let bundleId, !bundleId.isEmpty else { return false }
        return scope.allowedBundleIds.contains(bundleId)
    }

    public static func admitTarget(bundleId: String?, scope: Scope) -> Result<Void, Failure> {
        permitsApp(bundleId: bundleId, scope: scope) ? .success(()) : .failure(.appNotAllowed)
    }

    /// Clipboard mutation is refused for named sessions, strict locks without
    /// `--allow-global`, and scopes that disable clipboard write.
    public static func admitClipboard(write: Bool, namedSession: Bool, strictLock: Bool,
                                      allowGlobal: Bool, scope: Scope) -> Result<Void, Failure> {
        if namedSession { return .failure(.namedClipboard) }
        if strictLock && !allowGlobal { return .failure(.clipboardDenied) }
        if write && !scope.clipboardWrite { return .failure(.clipboardDenied) }
        if !write && !scope.clipboardRead { return .failure(.clipboardDenied) }
        return .success(())
    }

    public static func parseRecord(_ object: [String: Any]) -> Result<Scope, Failure> {
        let apps = (object["allowedBundleIds"] as? [String]) ?? (object["apps"] as? [String]) ?? []
        switch normalize(apps) {
        case .failure(let error): return .failure(error)
        case .success(let ids):
            let read = object["clipboardRead"] as? Bool ?? true
            let write = object["clipboardWrite"] as? Bool ?? true
            return .success(Scope(allowedBundleIds: ids, clipboardRead: read, clipboardWrite: write))
        }
    }

    public static func jsonObject(_ scope: Scope) -> [String: Any] {
        [
            "schema": schema,
            "allowedBundleIds": scope.allowedBundleIds,
            "clipboardRead": scope.clipboardRead,
            "clipboardWrite": scope.clipboardWrite,
            "unrestricted": scope.allowedBundleIds.isEmpty,
        ]
    }
}
