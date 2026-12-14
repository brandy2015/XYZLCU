import AppKit
import ApplicationServices
import CoreGraphics
import Darwin
import Foundation
import Security

struct SigningIdentity: Codable {
    let identifier: String?
    let teamIdentifier: String?
    let designatedRequirement: String?
    let status: Int32
}

struct IdentityReport: Codable {
    let schema: Int
    let bundleIdentifier: String?
    let executablePath: String?
    let pid: Int32
    let parentPID: Int32
    let uid: UInt32
    let osVersion: String
    let launchMode: String
    let signing: SigningIdentity
    let accessibility: Bool
    let screenRecording: Bool
    let inputMonitoring: Bool
    let permissionAttributionVerified: Bool
    let passiveCheckOnly: Bool
}

func signingIdentity() -> SigningIdentity {
    var code: SecCode?
    let selfStatus = SecCodeCopySelf([], &code)
    guard selfStatus == errSecSuccess, let code else {
        return SigningIdentity(identifier: nil, teamIdentifier: nil, designatedRequirement: nil, status: selfStatus)
    }
    var staticCode: SecStaticCode?
    let staticStatus = SecCodeCopyStaticCode(code, [], &staticCode)
    guard staticStatus == errSecSuccess, let staticCode else {
        return SigningIdentity(identifier: nil, teamIdentifier: nil, designatedRequirement: nil, status: staticStatus)
    }
    var details: CFDictionary?
    let status = SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &details)
    let values = details as? [String: Any] ?? [:]
    var requirement: SecRequirement?
    var description: CFString?
    let requirementStatus = SecCodeCopyDesignatedRequirement(staticCode, [], &requirement)
    if requirementStatus == errSecSuccess, let requirement {
        _ = SecRequirementCopyString(requirement, [], &description)
    }
    return SigningIdentity(
        identifier: values[kSecCodeInfoIdentifier as String] as? String,
        teamIdentifier: values[kSecCodeInfoTeamIdentifier as String] as? String,
        designatedRequirement: description as String?,
        status: status == errSecSuccess ? requirementStatus : status
    )
}

func report(mode: String) -> IdentityReport {
    IdentityReport(
        schema: 1,
        bundleIdentifier: Bundle.main.bundleIdentifier,
        executablePath: Bundle.main.executableURL?.path,
        pid: getpid(),
        parentPID: getppid(),
        uid: getuid(),
        osVersion: ProcessInfo.processInfo.operatingSystemVersionString,
        launchMode: mode,
        signing: signingIdentity(),
        accessibility: AXIsProcessTrusted(),
        screenRecording: CGPreflightScreenCaptureAccess(),
        inputMonitoring: CGPreflightListenEventAccess(),
        permissionAttributionVerified: false,
        passiveCheckOnly: true
    )
}

func encode(_ value: IdentityReport) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    return try encoder.encode(value)
}

@MainActor
final class ProbeDelegate: NSObject, NSApplicationDelegate {
    private let mode: String
    private let reportURL: URL?

    init(mode: String, reportURL: URL?) {
        self.mode = mode
        self.reportURL = reportURL
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let data = try encode(report(mode: mode))
            if let reportURL {
                try data.write(to: reportURL, options: .withoutOverwriting)
            } else {
                FileHandle.standardOutput.write(data)
                FileHandle.standardOutput.write(Data([10]))
            }
            NSApplication.shared.terminate(nil)
        } catch {
            FileHandle.standardError.write(Data("Agent probe failed: \(error)\n".utf8))
            exit(1)
        }
    }
}

@main
struct AgentIdentityProbe {
    @MainActor
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        if args == ["--guide-selftest"] {
            guard permissionGuideSelfTest() else { exit(1) }
            print("PASS: passive checks, explicit request policy, optional permission exclusion and revocation")
            return
        }
        if args == ["--guide"] {
            let app = NSApplication.shared
            app.setActivationPolicy(.regular)
            let delegate = GuideDelegate()
            app.delegate = delegate
            withExtendedLifetime(delegate) { app.run() }
            return
        }
        if args == ["--check"] {
            do {
                FileHandle.standardOutput.write(try encode(report(mode: "direct")))
                FileHandle.standardOutput.write(Data([10]))
            } catch {
                FileHandle.standardError.write(Data("Agent probe failed: \(error)\n".utf8))
                exit(1)
            }
            return
        }

        // Only an explicit, fresh report in a private test directory is accepted.
        // No IPC, control dispatch, input event, screenshot, or permission request.
        guard args.count == 2, args[0] == "--launch-report" else {
            FileHandle.standardError.write(Data("Usage: --check | --guide | --guide-selftest | --launch-report ABSOLUTE_REPORT_PATH\n".utf8))
            exit(2)
        }
        let path = args[1]
        let url = URL(fileURLWithPath: path)
        guard path.hasPrefix("/"), url.lastPathComponent == "identity-report.json" else { exit(2) }
        let directory = url.deletingLastPathComponent()
        var info = stat()
        guard lstat(directory.path, &info) == 0,
              (info.st_mode & S_IFMT) == S_IFDIR,
              info.st_uid == getuid(),
              (info.st_mode & 0o077) == 0,
              !FileManager.default.fileExists(atPath: url.path) else { exit(2) }

        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = ProbeDelegate(mode: "application", reportURL: url)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
