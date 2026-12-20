import XCTest
@testable import IdentityProof

final class AgentReadinessTests: XCTestCase {
    func testMissingDoctorReportStaysWarning() {
        let rows = AgentReadiness.doctorRows(from: nil)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].status, "warn")
        XCTAssertTrue(rows[0].detail.contains("doctor --mcp"))
    }

    func testDoctorLayersBecomeBilingualRows() {
        let report: [String: Any] = [
            "layers": [
                "binary": ["status": "pass", "detail": "Using core."],
                "mcp": ["status": "pass", "detail": "Handshake ok."],
                "tool": ["status": "pass", "detail": "focus_status completed."],
                "registration": ["status": "warn", "detail": "xyzlcu is not registered."],
            ],
        ]
        let rows = AgentReadiness.doctorRows(from: report)
        XCTAssertEqual(rows.map(\.id), ["binary", "mcp", "focus_status", "registration"])
        XCTAssertEqual(rows[3].status, "warn")
        XCTAssertTrue(rows[3].detail.contains("Secure MCP Tunnel"))
        XCTAssertTrue(rows[0].bilingualTitle.contains("核心程序"))
    }

    func testAssembleFailsClosedWhenAccessibilityMissing() {
        let object = AgentReadiness.assemble(accessibility: false, screenRecording: true, signingKind: "ad-hoc",
                                             stableSigning: false, doctor: ["layers": [:]])
        XCTAssertEqual(object["ready"] as? Bool, false)
        let rows = object["rows"] as? [[String: String]] ?? []
        XCTAssertEqual(rows.first { $0["id"] == "accessibility" }?["status"], "fail")
        XCTAssertEqual(rows.first { $0["id"] == "signing" }?["status"], "warn")
    }

    func testStableSigningPasses() {
        let row = AgentReadiness.signingRow(kind: "local-stable", stable: true)
        XCTAssertEqual(row.status, "pass")
        XCTAssertTrue(row.detail.contains("Stable local identity"))
    }
}
