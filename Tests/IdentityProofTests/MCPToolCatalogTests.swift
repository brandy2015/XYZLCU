import XCTest
@testable import IdentityProof

final class MCPToolCatalogTests: XCTestCase {
    func testObservationsAndExpectedTextChecksAreReadOnly() {
        XCTAssertTrue(MCPToolCatalog.registers("verify_text"))
        XCTAssertTrue(MCPToolCatalog.registers("observe"))
        XCTAssertFalse(MCPToolCatalog.readOnlyObservationTools.contains("act"))
    }

    func testParityToolsAreRegisteredAndLocateIsReadOnly() {
        XCTAssertEqual(MCPToolCatalog.parityTools, ["run_plan", "locate", "locate_click", "drag", "stroke"])
        XCTAssertTrue(MCPToolCatalog.registers("run_plan"))
        XCTAssertTrue(MCPToolCatalog.registers("locate_click"))
        XCTAssertTrue(MCPToolCatalog.readOnlyParityTools.contains("locate"))
        XCTAssertFalse(MCPToolCatalog.readOnlyParityTools.contains("locate_click"))
        XCTAssertFalse(MCPToolCatalog.registers("batch"))
    }

    func testLiveToolsAreRegisteredAndFrameReadsAreReadOnly() {
        XCTAssertEqual(MCPToolCatalog.liveTools, [
            "live_stream_start", "live_stream_stop", "live_stream_status", "live_latest_frame", "checked_click",
        ])
        XCTAssertTrue(MCPToolCatalog.registers("live_latest_frame"))
        XCTAssertTrue(MCPToolCatalog.registers("checked_click"))
        XCTAssertTrue(MCPToolCatalog.readOnlyLiveTools.contains("live_stream_status"))
        XCTAssertTrue(MCPToolCatalog.readOnlyLiveTools.contains("live_latest_frame"))
        XCTAssertFalse(MCPToolCatalog.readOnlyLiveTools.contains("checked_click"))
        XCTAssertFalse(MCPToolCatalog.readOnlyLiveTools.contains("live_stream_start"))
    }
}
