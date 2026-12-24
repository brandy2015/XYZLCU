import XCTest
@testable import IdentityProof

final class MCPToolCatalogTests: XCTestCase {
    func testParityToolsAreRegisteredAndLocateIsReadOnly() {
        XCTAssertEqual(MCPToolCatalog.parityTools, ["run_plan", "locate", "locate_click", "drag", "stroke"])
        XCTAssertTrue(MCPToolCatalog.registers("run_plan"))
        XCTAssertTrue(MCPToolCatalog.registers("locate_click"))
        XCTAssertTrue(MCPToolCatalog.readOnlyParityTools.contains("locate"))
        XCTAssertFalse(MCPToolCatalog.readOnlyParityTools.contains("locate_click"))
        XCTAssertFalse(MCPToolCatalog.registers("batch"))
    }
}
