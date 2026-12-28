#if os(macOS)
import Darwin
import Foundation
import XCTest
@testable import IdentityProof

final class UpgradeDiagnosticsTests: XCTestCase {
    private func object(_ code: String, message: String = "local fixture", pretty: Bool = true) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["ok": false, "code": code, "error": message],
                                   options: pretty ? [.prettyPrinted, .sortedKeys] : [])
    }

    func testOnlyKnownErrorCodesWithTheExpectedExitAreDisplayed() throws {
        let cases: [(String, Int32, UpgradeFailure)] = [
            ("UPDATE_USAGE_ERROR", 2, .usage), ("UPDATE_NETWORK_ERROR", 1, .network),
            ("UPDATE_VERIFICATION_FAILED", 1, .verification), ("UPDATE_INSTALL_FAILED", 1, .installation)
        ]
        for (code, exit, expected) in cases {
            let payload = try object(code)
            XCTAssertEqual(UpgradeDiagnostics.classify(payload, exitCode: exit), expected)
            XCTAssertEqual(UpgradeDiagnostics.classify(payload, exitCode: 9), .status(9))
            XCTAssertEqual(UpgradeDiagnostics.classify(try object(code, pretty: false), exitCode: exit), expected)
        }
        XCTAssertEqual(UpgradeDiagnostics.classify(try object("UNKNOWN"), exitCode: 1), .status(1))
    }

    func testBothFlushOrdersWithEscapedNestedDataAndUnicode() throws {
        let message = "测试 e\u{301} 🧪\n\"details\": \"{\\\"token\\\":\\\"SAMPLE-PRIVATE\\\"}\""
        let json = try object("UPDATE_NETWORK_ERROR", message: message) + Data([10])
        let error = Data("error: \(message)\n".utf8)
        for bytes in [json, error + json, json + error] {
            let result = UpgradeDiagnostics.classify(bytes, exitCode: 1)
            XCTAssertEqual(result, .network)
            XCTAssertFalse(result.localizationKey.contains("SAMPLE-PRIVATE"))
        }
    }

    func testOptionalCacheResultMustBeFromTheCLIContract() throws {
        for write in ["saved", "failed", "too_large", "not_attempted", "unexpected"] {
            let data = try JSONSerialization.data(withJSONObject: [
                "ok": false, "code": "UPDATE_NETWORK_ERROR", "error": "x", "cacheWrite": write
            ])
            let expected: UpgradeFailure = write == "unexpected" ? .status(1) : .network
            XCTAssertEqual(UpgradeDiagnostics.classify(data, exitCode: 1), expected)
        }
        let wrong = Data(#"{"ok":false,"code":"UPDATE_NETWORK_ERROR","error":"x","cacheWrite":true}"#.utf8)
        XCTAssertEqual(UpgradeDiagnostics.classify(wrong, exitCode: 1), .status(1))
    }

    func testIncompleteAmbiguousAndUntrustedTextIsNeverAUIMessage() throws {
        let valid = try object("UPDATE_INSTALL_FAILED")
        let unknown = try object("SAMPLE-PRIVATE")
        let duplicate = Data(#"{"ok":false,"code":"UPDATE_NETWORK_ERROR","code":"UPDATE_INSTALL_FAILED","error":"x"}"#.utf8)
        let wrongType = Data(#"{"ok":0,"code":"UPDATE_NETWORK_ERROR","error":"x"}"#.utf8)
        let nested = Data(#"{"nested":{"ok":false,"code":"UPDATE_NETWORK_ERROR","error":"x"}}"#.utf8)
        let added = Data(#"{"ok":false,"code":"UPDATE_NETWORK_ERROR","error":"x","extra":true}"#.utf8)
        for bytes in [Data(), Data([0xff]), Data(valid.dropLast()), duplicate, wrongType, nested, added,
                      valid + valid, unknown, Data("error: SAMPLE-PRIVATE\n".utf8) + valid,
                      valid + Data("\nerror: mismatch\n".utf8), Data("unstructured SAMPLE-PRIVATE".utf8)] {
            XCTAssertEqual(UpgradeDiagnostics.classify(bytes, exitCode: 1), .status(1))
        }
    }

    func testExactByteLimitAndOneExtraByte() throws {
        let json = try object("UPDATE_VERIFICATION_FAILED")
        let exact = json + Data(repeating: 32, count: UpgradeDiagnostics.maximumBytes - json.count)
        XCTAssertEqual(UpgradeDiagnostics.classify(exact, exitCode: 1), .verification)
        XCTAssertEqual(UpgradeDiagnostics.classify(exact + Data([10]), exitCode: 1), .status(1))
    }

    func testDescriptorIsPinnedAndOffsetUnchangedEvenAfterPathReplacement() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { do { try FileManager.default.removeItem(at: dir) } catch { XCTFail("Fixture cleanup failed: \(error)") } }
        let url = dir.appendingPathComponent("failure")
        try object("UPDATE_NETWORK_ERROR").write(to: url)
        let fd = open(url.path, O_RDWR | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { return XCTFail("Cannot open owned file") }
        defer { close(fd) }
        XCTAssertEqual(lseek(fd, 7, SEEK_SET), 7)
        try object("UPDATE_INSTALL_FAILED").write(to: url, options: .atomic)
        XCTAssertEqual(UpgradeDiagnostics.read(fd, exitCode: 1), .network)
        XCTAssertEqual(lseek(fd, 0, SEEK_CUR), 7)
        XCTAssertEqual(ftruncate(fd, 256 * 1024 * 1024), 0)
        XCTAssertEqual(UpgradeDiagnostics.read(fd, exitCode: 1), .status(1))
        XCTAssertEqual(lseek(fd, 0, SEEK_CUR), 7)
        XCTAssertEqual(UpgradeDiagnostics.read(-1, exitCode: 3), .status(3))
    }

    func testCacheRefusesOversizedRecordWithoutReplacingReadableData() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { do { try FileManager.default.removeItem(at: dir) } catch { XCTFail("Fixture cleanup failed: \(error)") } }
        let file = dir.appendingPathComponent("status.json")
        let record = UpdateStatusRecord(currentVersion: "1.0.0", checkedAt: "fixture")
        try UpdateStatusRecord.writeCache(record, to: file.path)
        var tooBig = record
        tooBig.notes = String(repeating: "x", count: UpdateConstants.maximumCacheBytes)
        XCTAssertThrowsError(try UpdateStatusRecord.writeCache(tooBig, to: file.path)) { error in
            guard case UpdateStatusRecord.CacheFailure.tooLarge = error else { return XCTFail("Wrong cache error") }
        }
        XCTAssertEqual(UpdateStatusRecord.readCache(from: file.path), record)
        let encoded = try Data(contentsOf: file)
        let exact = encoded + Data(repeating: 32, count: UpdateConstants.maximumCacheBytes - encoded.count)
        try exact.write(to: file, options: .atomic)
        XCTAssertEqual(UpdateStatusRecord.readCache(from: file.path), record)
        try (exact + Data([10])).write(to: file, options: .atomic)
        XCTAssertNil(UpdateStatusRecord.readCache(from: file.path))
    }

    func testCacheDoesNotFollowLinksOrOpenANamedPipeAsAStream() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { do { try FileManager.default.removeItem(at: dir) } catch { XCTFail("Fixture cleanup failed: \(error)") } }
        let source = dir.appendingPathComponent("source.json")
        let file = dir.appendingPathComponent("status.json")
        let record = UpdateStatusRecord(currentVersion: "1.0.0", checkedAt: "fixture")
        try UpdateStatusRecord.writeCache(record, to: source.path)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: source)
        XCTAssertNil(UpdateStatusRecord.readCache(from: file.path))
        XCTAssertEqual(record.persistCache(to: file.path), .failed)
        XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: file.path), source.path)
        try FileManager.default.removeItem(at: file)
        try FileManager.default.linkItem(at: source, to: file)
        XCTAssertNil(UpdateStatusRecord.readCache(from: file.path))
        XCTAssertEqual(record.persistCache(to: file.path), .failed)
        try FileManager.default.removeItem(at: file)
        XCTAssertEqual(mkfifo(file.path, 0o600), 0)
        XCTAssertNil(UpdateStatusRecord.readCache(from: file.path))
        XCTAssertEqual(record.persistCache(to: file.path), .failed)
        XCTAssertEqual(record.persistCache(to: source.path + "/"), .failed)
        XCTAssertEqual(record.persistCache(to: source.path + "\0trailing"), .failed)
        XCTAssertNil(UpdateStatusRecord.readCache(from: source.path + "\0trailing"))
        XCTAssertEqual(UpdateStatusRecord.readCache(from: source.path), record)
        XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: dir.path)), ["source.json", "status.json"])
    }

    func testCacheReplacesRatherThanEditingAPreviouslyOpenedRecord() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { do { try FileManager.default.removeItem(at: dir) } catch { XCTFail("Fixture cleanup failed: \(error)") } }
        let file = dir.appendingPathComponent("status.json")
        let first = UpdateStatusRecord(currentVersion: "1.0.0", checkedAt: "first")
        let last = UpdateStatusRecord(currentVersion: "1.0.1", checkedAt: "second")
        XCTAssertEqual(first.persistCache(to: file.path), .saved)
        let old = try FileHandle(forReadingFrom: file)
        defer { do { try old.close() } catch { XCTFail("Close failed: \(error)") } }
        XCTAssertEqual(last.persistCache(to: file.path), .saved)
        let original = try XCTUnwrap(old.readToEnd())
        XCTAssertEqual(try JSONDecoder().decode(UpdateStatusRecord.self, from: original), first)
        XCTAssertEqual(UpdateStatusRecord.readCache(from: file.path), last)
        let attrs = try FileManager.default.attributesOfItem(atPath: file.path)
        XCTAssertEqual(attrs[.posixPermissions] as? Int, 0o600)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), ["status.json"])
    }
}
#endif
