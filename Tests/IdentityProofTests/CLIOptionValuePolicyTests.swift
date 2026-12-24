import XCTest
@testable import IdentityProof

final class CLIOptionValuePolicyTests: XCTestCase {
    func testNegativeRegionOnLeftDisplayIsAccepted() {
        XCTAssertTrue(CLIOptionValuePolicy.accepts(option: "--region", value: "-1024,120,600,860"))
        XCTAssertTrue(CLIOptionValuePolicy.accepts(option: "--region", value: "-1024, -120, 600, 860"))
        XCTAssertTrue(CLIOptionValuePolicy.accepts(option: "--at", value: "-1472,920"))
        XCTAssertTrue(CLIOptionValuePolicy.accepts(option: "--region", value: "10,20,600,860"))
    }

    func testPlainNumbersAndTextStillWork() {
        XCTAssertTrue(CLIOptionValuePolicy.accepts(option: "--region", value: "0,0,100,100"))
        XCTAssertTrue(CLIOptionValuePolicy.accepts(option: "--display", value: "2"))
        XCTAssertTrue(CLIOptionValuePolicy.accepts(option: "scroll", value: "-3"))
        XCTAssertTrue(CLIOptionValuePolicy.accepts(option: "--title", value: "Safari"))
    }

    func testMissingValuesAreStillRejected() {
        XCTAssertFalse(CLIOptionValuePolicy.accepts(option: "--region", value: ""))
        XCTAssertFalse(CLIOptionValuePolicy.accepts(option: "--region", value: "  "))
        XCTAssertFalse(CLIOptionValuePolicy.accepts(option: "--region", value: "--fast"))
        XCTAssertFalse(CLIOptionValuePolicy.accepts(option: "--region", value: "-fast"))
        XCTAssertFalse(CLIOptionValuePolicy.accepts(option: "--region", value: "-1024,"))
        XCTAssertFalse(CLIOptionValuePolicy.accepts(option: "--region", value: "-1024,abc"))
        // Numeric lists are only values for coordinate-list options.
        XCTAssertFalse(CLIOptionValuePolicy.accepts(option: "--title", value: "-1,2"))
        XCTAssertFalse(CLIOptionValuePolicy.accepts(option: "--out", value: "-x.png"))
    }
}
