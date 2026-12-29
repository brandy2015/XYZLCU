#if os(macOS)
import AppKit
import XCTest
@testable import IdentityProof

final class PasteboardTransactionTests: XCTestCase {
    private func privateBoard(_ body: (NSPasteboard) throws -> Void) rethrows {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.clearContents()
        try body(board)
    }

    private func changed(_ body: () throws -> Void) {
        XCTAssertThrowsError(try body()) {
            XCTAssertEqual($0 as? PasteboardTransaction.Failure, .changed)
        }
    }

    func testRestoreMultipleItemsAndBinaryRepresentationOnce() throws {
        try privateBoard { board in
            let first = NSPasteboardItem(), second = NSPasteboardItem()
            let type = NSPasteboard.PasteboardType("com.example.fixture.binary")
            let bytes = Data([0, 255, 1, 2, 0])
            XCTAssertTrue(first.setString("alpha", forType: .string))
            XCTAssertTrue(first.setData(bytes, forType: type))
            XCTAssertTrue(second.setString("乙", forType: .string))
            XCTAssertTrue(board.writeObjects([first, second]))
            let snap = try PasteboardTransaction(board)
            try snap.stage("temporary")
            try snap.checkOwnership()
            XCTAssertEqual(board.string(forType: .string), "temporary")
            try snap.restore()
            let count = board.changeCount
            changed { try snap.restore() }
            changed { try snap.stage("again") }
            XCTAssertEqual(board.changeCount, count)
            let items = try XCTUnwrap(board.pasteboardItems)
            XCTAssertEqual(items.map { $0.string(forType: .string) }, ["alpha", "乙"])
            XCTAssertEqual(items.first?.data(forType: type), bytes)
        }
    }

    func testEmptyBoardAndEarlyFailureNeverClearAnUnownedBoard() throws {
        try privateBoard { board in
            let count = board.changeCount
            let snap = try PasteboardTransaction(board)
            changed { try snap.restore() }
            XCTAssertEqual(board.changeCount, count)
            try snap.stage("temporary")
            try snap.restore()
            XCTAssertEqual(board.pasteboardItems?.count, 0)
        }
    }

    func testChangeBeforeStagingProtectsNewCopy() throws {
        try privateBoard { board in
            let snap = try PasteboardTransaction(board)
            board.clearContents()
            XCTAssertTrue(board.setString("newer", forType: .string))
            let count = board.changeCount
            changed { try snap.stage("temporary") }
            changed { try snap.restore() }
            XCTAssertEqual(board.changeCount, count)
            XCTAssertEqual(board.string(forType: .string), "newer")
        }
    }

    func testNewCopyEvenOfIdenticalTextRevokesOwnership() throws {
        try privateBoard { board in
            for value in ["newer", "temporary"] {
                let snap = try PasteboardTransaction(board)
                try snap.stage("temporary")
                board.clearContents()
                XCTAssertTrue(board.setString(value, forType: .string))
                let count = board.changeCount
                changed { try snap.checkOwnership() }
                changed { try snap.restore() }
                XCTAssertEqual(board.changeCount, count)
                XCTAssertEqual(board.string(forType: .string), value)
            }
        }
    }

    func testChangesDuringSnapshotAndCancellationDoNotWrite() throws {
        try privateBoard { board in
            enum Cancelled: Error { case stop }
            XCTAssertTrue(board.setString("initial", forType: .string))
            var ticks = 0
            changed {
                _ = try PasteboardTransaction(board) {
                    ticks += 1
                    if ticks == 2 {
                        board.clearContents()
                        XCTAssertTrue(board.setString("newer", forType: .string))
                    }
                }
            }
            let count = board.changeCount
            XCTAssertThrowsError(try PasteboardTransaction(board) { throw Cancelled.stop }) {
                XCTAssertTrue($0 is Cancelled)
            }
            XCTAssertEqual(board.changeCount, count)
            XCTAssertEqual(board.string(forType: .string), "newer")
        }
    }
}
#endif
