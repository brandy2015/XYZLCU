import Foundation
import Security

/// The app links this concrete host. No preference, environment override or
/// model-provided path can select a different planner. Use the system temp root.
enum QuickActionCodexHost {
    static var temporaryDirectory: URL { FileManager.default.temporaryDirectory }

    static func verifiedPlanner() throws -> URL {
        let bundle = "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app"
        let binary = URL(fileURLWithPath: bundle).appendingPathComponent("Contents/MacOS/codex")
        let requirement = #"anchor apple generic and identifier "codex" and certificate leaf[subject.OU] = "2DC432GLL2""#
        var rule: SecRequirement?
        var code: SecStaticCode?
        let flags = SecCSFlags(rawValue: 0)
        guard FileManager.default.isExecutableFile(atPath: binary.path),
              SecRequirementCreateWithString(requirement as CFString, flags, &rule) == errSecSuccess, let rule,
              SecStaticCodeCreateWithPath(binary as CFURL, flags, &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSStrictValidate), rule) == errSecSuccess
        else { throw QuickActionCodexRunner.Failure.unavailable }
        return binary
    }
}
