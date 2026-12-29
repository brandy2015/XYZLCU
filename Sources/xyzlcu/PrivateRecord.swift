import Foundation
#if SWIFT_PACKAGE
import IdentityProof
#endif

/// Keep the CLI's existing policy exit code for private record failures.
func publishPrivateRecord(_ data: Data, to path: String) throws {
    do {
        try AgentControlStorage.publishPrivateRecord(data, to: path)
    } catch AgentControlStorage.Failure.publication(let detail) {
        try fail(detail, code: 6)
    }
}
