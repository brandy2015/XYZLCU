import ApplicationServices
import XCTest
@testable import IdentityProof

final class AXFallbackDispositionTests: XCTestCase {
    func testOnlyMatchingExplicitUnsupportedMayFallBack() {
        XCTAssertEqual(AXFallbackDisposition.classify(.success, operation: .action), .accepted)
        XCTAssertEqual(AXFallbackDisposition.classify(.success, operation: .attributeWrite), .accepted)
        XCTAssertEqual(AXFallbackDisposition.classify(.notImplemented, operation: .action), .unsupported)
        XCTAssertEqual(AXFallbackDisposition.classify(.notImplemented, operation: .attributeWrite), .unsupported)
        XCTAssertEqual(AXFallbackDisposition.classify(.actionUnsupported, operation: .action), .unsupported)
        XCTAssertEqual(AXFallbackDisposition.classify(.attributeUnsupported, operation: .attributeWrite), .unsupported)
        XCTAssertEqual(AXFallbackDisposition.classify(.attributeUnsupported, operation: .action), .uncertain)
        XCTAssertEqual(AXFallbackDisposition.classify(.actionUnsupported, operation: .attributeWrite), .uncertain)
    }

    func testAmbiguousAndInvalidProviderRepliesCannotAuthorizeFallback() {
        for status: AXError in [.cannotComplete, .failure, .illegalArgument, .invalidUIElement, .apiDisabled, .noValue] {
            XCTAssertEqual(AXFallbackDisposition.classify(status, operation: .action), .uncertain)
            XCTAssertEqual(AXFallbackDisposition.classify(status, operation: .attributeWrite), .uncertain)
        }
    }
}
