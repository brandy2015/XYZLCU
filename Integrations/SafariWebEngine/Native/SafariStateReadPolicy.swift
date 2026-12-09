import Foundation

/// Only repeat read-only Safari extension discovery. This policy never sends
/// or replays a native message and never changes an extension election.
@MainActor
enum SafariStateReadPolicy {
    struct Failure: Sendable {
        let domain: String
        let code: Int
    }

    struct Outcome: Sendable {
        let enabled: Bool?
        let attempts: Int
        let failure: Failure?
    }

    private static let delays: [UInt64] = [150_000_000, 300_000_000, 600_000_000]

    static func read(
        query: @MainActor () async throws -> Bool,
        pause: @MainActor (UInt64) async throws -> Void = { try await Task.sleep(nanoseconds: $0) },
        shouldContinue: @MainActor () -> Bool = { true }
    ) async -> Outcome {
        var attempts = 0
        func cancelled() -> Outcome {
            Outcome(enabled: nil, attempts: attempts,
                    failure: Failure(domain: "XYZLCUStateReadCancelled", code: 1))
        }

        for index in 0...delays.count {
            guard !Task.isCancelled, shouldContinue() else { return cancelled() }
            attempts += 1
            do {
                let enabled = try await query()
                guard !Task.isCancelled, shouldContinue() else { return cancelled() }
                return Outcome(enabled: enabled, attempts: attempts, failure: nil)
            } catch {
                guard !Task.isCancelled, shouldContinue() else { return cancelled() }
                let systemError = error as NSError
                let failure = Failure(domain: systemError.domain, code: systemError.code)
                // SDK SFErrorNoExtensionFound == 1. A transient discovery
                // error does not establish that the extension is disabled.
                guard failure.domain == "SFErrorDomain", failure.code == 1,
                      index < delays.count else {
                    return Outcome(enabled: nil, attempts: attempts, failure: failure)
                }
                do {
                    try await pause(delays[index])
                } catch {
                    return cancelled()
                }
            }
        }

        return cancelled()
    }
}
