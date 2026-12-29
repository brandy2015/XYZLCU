import Foundation

public enum UpdateConstants {
    public static let defaultRepo = "brandy2015/XYZLCU"
    public static let expectedTeamID = "9GZYHL8TWB"
    public static let defaultCheckIntervalSeconds: TimeInterval = 6 * 3600
    public static let defaultLaunchCheckDelaySeconds: TimeInterval = 15
    public static let cacheFileName = "update-status.json"
    public static let maximumCacheBytes = 1_048_576

    public static func defaultCachePath(home: String = NSHomeDirectory()) -> String {
        return (home as NSString).appendingPathComponent(".xyzlcu/" + cacheFileName)
    }

    public static func releaseAPIURL(repo: String = defaultRepo, overrideURL: String? = nil) -> URL? {
        if let overrideURL {
            let trimmed = overrideURL.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return URL(string: trimmed)
            }
        }
        let cleaned = repo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned.contains("/") else { return nil }
        return URL(string: "https://api.github.com/repos/\(cleaned)/releases/latest")
    }
}

public enum UpdatePolicyError: Error, Equatable, Sendable, CustomStringConvertible {
    case invalidReleaseJSON(String)
    case draftRelease
    case missingVersion(String)
    case missingArchiveAsset(String)
    case missingChecksumEntry(String)
    case invalidChecksumFormat(String)
    case checksumMismatch(expected: String, actual: String)
    case adHocSignatureRejected(String)
    case invalidSigningAuthority(String)
    case teamIDMismatch(expected: String, actual: String?)

    public var description: String {
        switch self {
        case .invalidReleaseJSON(let msg): return "Invalid GitHub release JSON: \(msg)"
        case .draftRelease: return "GitHub release is a draft."
        case .missingVersion(let tag): return "Could not parse semantic version from tag '\(tag)'."
        case .missingArchiveAsset(let name): return "Release archive asset not found (expected \(name))."
        case .missingChecksumEntry(let name): return "SHA256SUMS does not contain an entry for '\(name)'."
        case .invalidChecksumFormat(let value): return "Invalid SHA-256 digest format: '\(value)'."
        case .checksumMismatch(let expected, let actual): return "SHA-256 mismatch: expected \(expected), got \(actual)."
        case .adHocSignatureRejected(let detail): return "Ad-hoc signature rejected: \(detail)"
        case .invalidSigningAuthority(let detail): return "Developer ID Application authority required: \(detail)"
        case .teamIDMismatch(let expected, let actual): return "Team ID mismatch: expected \(expected), got \(actual ?? "none")."
        }
    }
}

public struct SemanticVersion: Comparable, Equatable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: String?

    public init(major: Int, minor: Int, patch: Int, prerelease: String? = nil) {
        self.major = major
        self.minor = minor
        self.patch = patch
        if let prerelease, !prerelease.isEmpty {
            self.prerelease = prerelease
        } else {
            self.prerelease = nil
        }
    }

    public init?(parsing raw: String) {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("v") || text.hasPrefix("V") {
            text.removeFirst()
        }
        guard !text.isEmpty else { return nil }
        if let plusIdx = text.firstIndex(of: "+") {
            text = String(text[..<plusIdx])
        }
        let corePart: String
        let prePart: String?
        if let dashIdx = text.firstIndex(of: "-") {
            corePart = String(text[..<dashIdx])
            let suffix = String(text[text.index(after: dashIdx)...])
            guard !suffix.isEmpty else { return nil }
            prePart = suffix
        } else {
            corePart = text
            prePart = nil
        }
        let components = corePart.split(separator: ".", omittingEmptySubsequences: false)
        guard components.count == 3,
              let maj = Int(components[0]), maj >= 0,
              let min = Int(components[1]), min >= 0,
              let pat = Int(components[2]), pat >= 0 else {
            return nil
        }
        self.major = maj
        self.minor = min
        self.patch = pat
        self.prerelease = prePart
    }

    public var description: String {
        if let prerelease {
            return "\(major).\(minor).\(patch)-\(prerelease)"
        }
        return "\(major).\(minor).\(patch)"
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }
        switch (lhs.prerelease, rhs.prerelease) {
        case (nil, nil):
            return false
        case (_?, nil):
            return true
        case (nil, _?):
            return false
        case (let l?, let r?):
            let lParts = l.split(separator: ".", omittingEmptySubsequences: false)
            let rParts = r.split(separator: ".", omittingEmptySubsequences: false)
            let count = min(lParts.count, rParts.count)
            for i in 0..<count {
                if lParts[i] == rParts[i] { continue }
                if let li = Int(lParts[i]), let ri = Int(rParts[i]) {
                    return li < ri
                }
                if Int(lParts[i]) != nil { return true }
                if Int(rParts[i]) != nil { return false }
                return lParts[i] < rParts[i]
            }
            return lParts.count < rParts.count
        }
    }
}

public struct GitHubReleaseInfo: Equatable, Sendable {
    public let tagName: String
    public let version: String
    public let releaseURL: String
    public let assetName: String
    public let assetURL: String
    public let checksumsURL: String?
    public let publishedAt: String?
    public let notes: String?

    public init(tagName: String,
                version: String,
                releaseURL: String,
                assetName: String,
                assetURL: String,
                checksumsURL: String?,
                publishedAt: String?,
                notes: String?) {
        self.tagName = tagName
        self.version = version
        self.releaseURL = releaseURL
        self.assetName = assetName
        self.assetURL = assetURL
        self.checksumsURL = checksumsURL
        self.publishedAt = publishedAt
        self.notes = notes
    }

    public static func parse(jsonData: Data) -> Result<GitHubReleaseInfo, UpdatePolicyError> {
        guard let root = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            return .failure(.invalidReleaseJSON("root is not a JSON object"))
        }
        if root["draft"] as? Bool == true {
            return .failure(.draftRelease)
        }
        guard let tagName = root["tag_name"] as? String, !tagName.isEmpty else {
            return .failure(.invalidReleaseJSON("missing tag_name"))
        }
        guard let semver = SemanticVersion(parsing: tagName) else {
            return .failure(.missingVersion(tagName))
        }
        let normalizedVersion = semver.description
        let expectedZip = "xyzlcu-v\(normalizedVersion)-macos-universal.zip"
        let assets = root["assets"] as? [[String: Any]] ?? []

        var archiveAsset: (name: String, url: String)?
        var fallbackArchiveAsset: (name: String, url: String)?
        var checksumsURL: String?

        for asset in assets {
            guard let name = asset["name"] as? String,
                  let downloadURL = asset["browser_download_url"] as? String,
                  !downloadURL.isEmpty else { continue }
            if name == expectedZip {
                archiveAsset = (name, downloadURL)
            } else if name.hasPrefix("xyzlcu-") && name.hasSuffix("-macos-universal.zip") && fallbackArchiveAsset == nil {
                fallbackArchiveAsset = (name, downloadURL)
            } else if name == "SHA256SUMS" {
                checksumsURL = downloadURL
            }
        }

        guard let chosenArchive = archiveAsset ?? fallbackArchiveAsset else {
            return .failure(.missingArchiveAsset(expectedZip))
        }
        let releaseURL = (root["html_url"] as? String) ?? "https://github.com/\(UpdateConstants.defaultRepo)/releases/tag/\(tagName)"
        let publishedAt = root["published_at"] as? String
        let notes = root["body"] as? String

        return .success(GitHubReleaseInfo(
            tagName: tagName,
            version: normalizedVersion,
            releaseURL: releaseURL,
            assetName: chosenArchive.name,
            assetURL: chosenArchive.url,
            checksumsURL: checksumsURL,
            publishedAt: publishedAt,
            notes: notes
        ))
    }
}

public struct UpdateStatusRecord: Codable, Equatable, Sendable {
    public var currentVersion: String
    public var latestVersion: String?
    public var updateAvailable: Bool
    public var releaseUrl: String?
    public var assetName: String?
    public var assetUrl: String?
    public var checksumsUrl: String?
    public var publishedAt: String?
    public var notes: String?
    public var checkedAt: String
    public var expectedTeamId: String
    public var error: String?

    public init(currentVersion: String,
                latestVersion: String? = nil,
                updateAvailable: Bool = false,
                releaseUrl: String? = nil,
                assetName: String? = nil,
                assetUrl: String? = nil,
                checksumsUrl: String? = nil,
                publishedAt: String? = nil,
                notes: String? = nil,
                checkedAt: String,
                expectedTeamId: String = UpdateConstants.expectedTeamID,
                error: String? = nil) {
        self.currentVersion = currentVersion
        self.latestVersion = latestVersion
        self.updateAvailable = updateAvailable
        self.releaseUrl = releaseUrl
        self.assetName = assetName
        self.assetUrl = assetUrl
        self.checksumsUrl = checksumsUrl
        self.publishedAt = publishedAt
        self.notes = notes
        self.checkedAt = checkedAt
        self.expectedTeamId = expectedTeamId
        self.error = error
    }

    public static func iso8601Now(_ date: Date = Date()) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }

    public static func evaluate(currentVersion: String,
                                release: GitHubReleaseInfo,
                                checkedAt: String = iso8601Now(),
                                expectedTeamId: String = UpdateConstants.expectedTeamID) -> UpdateStatusRecord {
        let available: Bool
        if let current = SemanticVersion(parsing: currentVersion),
           let latest = SemanticVersion(parsing: release.version) {
            available = current < latest
        } else {
            available = currentVersion != release.version
        }
        return UpdateStatusRecord(
            currentVersion: SemanticVersion(parsing: currentVersion)?.description ?? currentVersion,
            latestVersion: release.version,
            updateAvailable: available,
            releaseUrl: release.releaseURL,
            assetName: release.assetName,
            assetUrl: release.assetURL,
            checksumsUrl: release.checksumsURL,
            publishedAt: release.publishedAt,
            notes: release.notes,
            checkedAt: checkedAt,
            expectedTeamId: expectedTeamId,
            error: nil
        )
    }

    public static func failed(currentVersion: String,
                              error: String,
                              checkedAt: String = iso8601Now(),
                              expectedTeamId: String = UpdateConstants.expectedTeamID,
                              previous: UpdateStatusRecord? = nil) -> UpdateStatusRecord {
        let normalizedCurrent = SemanticVersion(parsing: currentVersion)?.description ?? currentVersion
        var available = false
        if let prevLatest = previous?.latestVersion,
           let cur = SemanticVersion(parsing: normalizedCurrent),
           let lat = SemanticVersion(parsing: prevLatest) {
            available = cur < lat
        }
        return UpdateStatusRecord(
            currentVersion: normalizedCurrent,
            latestVersion: previous?.latestVersion,
            updateAvailable: available,
            releaseUrl: previous?.releaseUrl,
            assetName: previous?.assetName,
            assetUrl: previous?.assetUrl,
            checksumsUrl: previous?.checksumsUrl,
            publishedAt: previous?.publishedAt,
            notes: previous?.notes,
            checkedAt: checkedAt,
            expectedTeamId: expectedTeamId,
            error: error
        )
    }

    public func reconciled(withCurrentVersion runningVersion: String) -> UpdateStatusRecord {
        let normalizedRunning = SemanticVersion(parsing: runningVersion)?.description ?? runningVersion
        var copy = self
        copy.currentVersion = normalizedRunning
        if let latest = copy.latestVersion,
           let cur = SemanticVersion(parsing: normalizedRunning),
           let lat = SemanticVersion(parsing: latest) {
            copy.updateAvailable = cur < lat
        } else {
            copy.updateAvailable = false
        }
        return copy
    }

    public static func readCache(from path: String) -> UpdateStatusRecord? {
        #if os(macOS)
        guard let data = UpdateFileRead.cache(path: path, limit: UpdateConstants.maximumCacheBytes) else { return nil }
        #else
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { return nil }
        #endif
        return try? JSONDecoder().decode(UpdateStatusRecord.self, from: data)
    }

    public enum CacheFailure: Error { case tooLarge, unsafeDestination }
    public enum CacheWrite: String, Sendable {
        case notAttempted = "not_attempted"
        case saved
        case tooLarge = "too_large"
        case failed
    }

    /// Cache I/O is advisory. Preserve the update result and report the
    /// separate storage outcome without reflecting paths or system errors.
    public func persistCache(to path: String) -> CacheWrite {
        do {
            try Self.writeCache(self, to: path)
            return .saved
        } catch CacheFailure.tooLarge { return .tooLarge }
        catch { return .failed }
    }

    public static func writeCache(_ record: UpdateStatusRecord, to path: String) throws {
        guard !path.isEmpty, !path.hasSuffix("/"), !path.utf8.contains(0) else { throw CacheFailure.unsafeDestination }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        var data = try encoder.encode(record)
        data.append(0x0A)
        guard data.count <= UpdateConstants.maximumCacheBytes else { throw CacheFailure.tooLarge }
        let parent = (path as NSString).deletingLastPathComponent
        let directory = parent.isEmpty ? "." : parent
        try FileManager.default.createDirectory(
            atPath: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        #if os(macOS)
        try UpdateCacheWriter.write(data, directory: directory, name: (path as NSString).lastPathComponent)
        #else
        try data.write(to: URL(fileURLWithPath: path), options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
        #endif
    }
}

public enum UpdateVerification {
    public struct CodesignInspection: Equatable, Sendable {
        public let authorities: [String]
        public let teamIdentifier: String?
        public let isAdHoc: Bool
        public let isDeveloperID: Bool
        public let hasHardenedRuntime: Bool

        public init(authorities: [String],
                    teamIdentifier: String?,
                    isAdHoc: Bool,
                    isDeveloperID: Bool,
                    hasHardenedRuntime: Bool) {
            self.authorities = authorities
            self.teamIdentifier = teamIdentifier
            self.isAdHoc = isAdHoc
            self.isDeveloperID = isDeveloperID
            self.hasHardenedRuntime = hasHardenedRuntime
        }
    }

    public static func isValidSHA256Hex(_ value: String) -> Bool {
        guard value.count == 64 else { return false }
        for scalar in value.unicodeScalars {
            let v = scalar.value
            let isHex = (v >= 48 && v <= 57) || (v >= 65 && v <= 70) || (v >= 97 && v <= 102)
            if !isHex { return false }
        }
        return true
    }

    public static func parseSHA256Sums(_ text: String, forAsset assetName: String) -> String? {
        let targetBase = (assetName as NSString).lastPathComponent
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let spaceIdx = line.firstIndex(where: { $0 == " " || $0 == "\t" }) else { continue }
            let digest = String(line[..<spaceIdx]).lowercased()
            guard isValidSHA256Hex(digest) else { continue }
            var namePart = String(line[spaceIdx...]).trimmingCharacters(in: .whitespaces)
            if namePart.hasPrefix("*") {
                namePart.removeFirst()
            }
            if namePart == assetName || (namePart as NSString).lastPathComponent == targetBase {
                return digest
            }
        }
        return nil
    }

    public static func verifySHA256(actualHex: String,
                                    checksumsText: String,
                                    assetName: String) -> Result<String, UpdatePolicyError> {
        let normalizedActual = actualHex.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard isValidSHA256Hex(normalizedActual) else {
            return .failure(.invalidChecksumFormat(actualHex))
        }
        guard let expected = parseSHA256Sums(checksumsText, forAsset: assetName) else {
            return .failure(.missingChecksumEntry(assetName))
        }
        guard normalizedActual == expected else {
            return .failure(.checksumMismatch(expected: expected, actual: normalizedActual))
        }
        return .success(normalizedActual)
    }

    public static func parseCodesignDetails(_ stderrText: String) -> CodesignInspection {
        var authorities: [String] = []
        var teamIdentifier: String?
        var isAdHoc = false
        var hasHardenedRuntime = false

        for rawLine in stderrText.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("Authority=") {
                authorities.append(String(line.dropFirst("Authority=".count)))
            } else if line.hasPrefix("TeamIdentifier=") {
                let value = String(line.dropFirst("TeamIdentifier=".count)).trimmingCharacters(in: .whitespaces)
                if !value.isEmpty && value != "not set" {
                    teamIdentifier = value
                }
            } else if line == "Signature=adhoc" || line.contains("Signature=adhoc") {
                isAdHoc = true
            } else if line.hasPrefix("CodeDirectory ") && line.contains("(runtime)") {
                hasHardenedRuntime = true
            }
        }

        let isDeveloperID = authorities.contains { $0.hasPrefix("Developer ID Application:") }
        return CodesignInspection(
            authorities: authorities,
            teamIdentifier: teamIdentifier,
            isAdHoc: isAdHoc,
            isDeveloperID: isDeveloperID,
            hasHardenedRuntime: hasHardenedRuntime
        )
    }

    public static func verifyCodesignDetails(_ stderrText: String,
                                             expectedTeamID: String = UpdateConstants.expectedTeamID,
                                             allowAdHoc: Bool = false) -> Result<CodesignInspection, UpdatePolicyError> {
        let info = parseCodesignDetails(stderrText)
        if allowAdHoc {
            return .success(info)
        }
        if info.isAdHoc {
            return .failure(.adHocSignatureRejected("binary is ad-hoc signed"))
        }
        guard info.isDeveloperID else {
            let found = info.authorities.first ?? "none"
            return .failure(.invalidSigningAuthority("found '\(found)'"))
        }
        guard info.teamIdentifier == expectedTeamID else {
            return .failure(.teamIDMismatch(expected: expectedTeamID, actual: info.teamIdentifier))
        }
        return .success(info)
    }
}
