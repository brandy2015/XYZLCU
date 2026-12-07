import XCTest
@testable import IdentityProof

final class SchedulerResourceControllerTests: XCTestCase {
    func testHealthyRecoveryAndCeiling() {
        var policy = SchedulerResourceController(ceiling: 4)
        XCTAssertEqual(policy.limit, 1)
        for expected in [1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4, 4] {
            XCTAssertEqual(policy.update(cpuBusy: 0.2, pressure: .normal), expected)
        }
        XCTAssertEqual(policy.update(cpuBusy: 0.85, pressure: .normal), 1)
        XCTAssertEqual(policy.update(cpuBusy: 0.3, pressure: .normal), 1)
        XCTAssertEqual(policy.update(cpuBusy: 0.3, pressure: .normal), 1)
        XCTAssertEqual(policy.update(cpuBusy: 0.3, pressure: .normal), 2)
    }

    func testMemoryPressureAndUnknownSamples() {
        var policy = SchedulerResourceController(ceiling: 2)
        for _ in 0..<3 { _ = policy.update(cpuBusy: 0.1, pressure: .normal) }
        XCTAssertEqual(policy.limit, 2)
        XCTAssertEqual(policy.update(cpuBusy: 0.1, pressure: .warning), 1)
        XCTAssertEqual(policy.update(cpuBusy: 0.1, pressure: .critical), 0)
        XCTAssertEqual(policy.update(cpuBusy: nil, pressure: .normal), 0)
        XCTAssertEqual(policy.update(cpuBusy: 0.1, pressure: .normal), 0)
        XCTAssertEqual(policy.update(cpuBusy: 0.1, pressure: .normal), 0)
        XCTAssertEqual(policy.update(cpuBusy: 0.1, pressure: .normal), 1)
        for _ in 0..<3 { _ = policy.update(cpuBusy: 0.1, pressure: .normal) }
        XCTAssertEqual(policy.limit, 2)
        XCTAssertEqual(policy.update(cpuBusy: .nan, pressure: .normal), 1)
        XCTAssertEqual(policy.update(cpuBusy: -0.1, pressure: .normal), 1)
        XCTAssertEqual(policy.update(cpuBusy: 1.1, pressure: .normal), 1)
    }

    func testInterruptedRecoveryAndFixedCeiling() {
        var policy = SchedulerResourceController(ceiling: 2)
        for _ in 0..<2 { _ = policy.update(cpuBusy: 0.6, pressure: .normal) }
        XCTAssertEqual(policy.update(cpuBusy: 0.7, pressure: .normal), 1)
        for _ in 0..<2 { XCTAssertEqual(policy.update(cpuBusy: 0.2, pressure: .normal), 1) }
        XCTAssertEqual(policy.update(cpuBusy: 0.2, pressure: .normal), 2)
        var fixed = SchedulerResourceController(ceiling: 1)
        for _ in 0..<12 { XCTAssertEqual(fixed.update(cpuBusy: 0, pressure: .normal), 1) }
        XCTAssertEqual(fixed.update(cpuBusy: 0, pressure: .critical), 0)
        XCTAssertEqual(fixed.update(cpuBusy: 0.7, pressure: .normal), 1)
    }
}
