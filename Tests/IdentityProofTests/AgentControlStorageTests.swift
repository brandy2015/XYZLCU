#if os(macOS)
import Darwin
import XCTest
@testable import IdentityProof

final class AgentControlStorageTests: XCTestCase {
    private func withDirectory(_ body: (String, String) throws -> Void) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("xyzlcu-control-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer {
            do { try FileManager.default.removeItem(at: root) }
            catch { XCTFail("Could not release test directory: \(error)") }
        }
        try body(root.path, root.appendingPathComponent("agent-control.json").path)
    }

    func testMissingAndUnreadableGuideSettingsAreDifferent() throws {
        try withDirectory { directory, _ in
            let path = directory + "/" + GuideModeState.fileName
            XCTAssertFalse(try AgentControlStorage.readGuideMode(at: path))
            for enabled in [true, false] {
                let record = GuideModeState.Record(enabled: enabled, updatedAt: 42)
                let data = try JSONSerialization.data(withJSONObject: record.object)
                try AgentControlStorage.publishPrivateRecord(data, to: path)
                XCTAssertEqual(try AgentControlStorage.readGuideMode(at: path), enabled)
            }
            for text in [
                "{", "[]", "{}", #"{"schema":"wrong","enabled":false}"#,
                #"{"schema":"xyzlcu-guide-mode-v1"}"#,
                #"{"schema":"xyzlcu-guide-mode-v1","enabled":0}"#,
                #"{"schema":"xyzlcu-guide-mode-v1","enabled":true,"enabled":false}"#
            ] {
                try AgentControlStorage.publishPrivateRecord(Data(text.utf8), to: path)
                XCTAssertThrowsError(try AgentControlStorage.readGuideMode(at: path), text)
            }
        }
    }

    func testScopeRoundTripAtMaximumApplicationCountAndLegacyLists() throws {
        try withDirectory { directory, _ in
            let path = directory + "/session-scope.json"
            XCTAssertEqual(try AgentControlStorage.readSessionScope(at: path), .init())
            let apps = (0..<SessionScopePolicy.maxApps).map { index -> String in
                let id = "com.example.\(index)."
                return id + String(repeating: "a", count: 255 - id.utf8.count)
            }
            let scope = SessionScopePolicy.Scope(allowedBundleIds: apps, clipboardRead: false, clipboardWrite: true)
            let data = try JSONSerialization.data(withJSONObject: SessionScopePolicy.jsonObject(scope),
                                                  options: [.prettyPrinted, .sortedKeys])
            XCTAssertGreaterThan(data.count, 8_192)
            try AgentControlStorage.publishPrivateRecord(data, to: path)
            XCTAssertEqual(try AgentControlStorage.readSessionScope(at: path), scope)
            for key in ["apps", "allowedBundleIds"] {
                let legacy: [String: Any] = [key: ["com.example.test", "com.example.test"], "clipboardWrite": false]
                try AgentControlStorage.publishPrivateRecord(JSONSerialization.data(withJSONObject: legacy), to: path)
                XCTAssertEqual(try AgentControlStorage.readSessionScope(at: path),
                               .init(allowedBundleIds: ["com.example.test"], clipboardRead: true, clipboardWrite: false))
            }
        }
    }

    func testDamagedScopeCannotBecomeUnrestricted() throws {
        try withDirectory { directory, _ in
            let path = directory + "/session-scope.json"
            for text in [
                "{", "[]", "{}", #"{"malformed":42}"#, #"{"schema":"wrong","apps":[]}"#,
                #"{"schema":"xyzlcu-session-scope-v1","allowedBundleIds":[]}"#,
                #"{"apps":["com.example.test"],"allowedBundleIds":[]}"#,
                #"{"apps":["com.example.test"],"unrestricted":true}"#,
                #"{"apps":[],"unrestricted":false}"#, #"{"apps":[" "]}"#,
                #"{"apps":[1]}"#, #"{"apps":"com.example.test"}"#,
                #"{"apps":["bad"]}"#, #"{"apps":[],"clipboardRead":1}"#,
                #"{"apps":[],"clipboardWrite":null}"#, #"{"apps":[],"clipboardWrite":"true"}"#,
                #"{"apps":["com.example.test"],"apps":[]}"#
            ] {
                try AgentControlStorage.publishPrivateRecord(Data(text.utf8), to: path)
                XCTAssertThrowsError(try AgentControlStorage.readSessionScope(at: path), text)
            }
            let tooMany = (0...SessionScopePolicy.maxApps).map { "com.test.\($0)" }
            let data = try JSONSerialization.data(withJSONObject: ["apps": tooMany])
            try AgentControlStorage.publishPrivateRecord(data, to: path)
            XCTAssertThrowsError(try AgentControlStorage.readSessionScope(at: path))
        }
    }

    func testGuideAndScopeRefuseNonRegularFilesAndLinks() throws {
        try withDirectory { directory, _ in
            let path = directory + "/settings"
            let other = directory + "/other"
            try AgentControlStorage.publishPrivateRecord(Data(#"{"apps":[]}"#.utf8), to: other)
            for create in [
                { mkfifo(path, 0o600) },
                { symlink(other, path) },
                { link(other, path) }
            ] {
                XCTAssertEqual(create(), 0)
                XCTAssertThrowsError(try AgentControlStorage.readSessionScope(at: path))
                XCTAssertThrowsError(try AgentControlStorage.readGuideMode(at: path))
                XCTAssertEqual(unlink(path), 0)
            }
            XCTAssertEqual(try AgentControlStorage.readSessionScope(at: other), .init())
        }
    }

    func testSpeedDoesNotReopenOrUseTheNextGrant() throws {
        try withDirectory { _, path in
            XCTAssertNil(try AgentControlStorage.read(at: path))
            for (command, mode, grant) in [("allow", AgentControlMode.confirm, true), ("emergency-stop", .stopped, false)] {
                try AgentControlStorage.applyMenuCommand(command, at: path, until: .now + .seconds(1))
                try AgentControlStorage.applyMenuCommand("speed-turbo", at: path, until: .now + .seconds(1))
                let record = try XCTUnwrap(AgentControlStorage.read(at: path))
                XCTAssertEqual(record.speed, .turbo)
                XCTAssertEqual(record.mode, mode)
                XCTAssertEqual(record.allowOnce, grant)
                var info = stat()
                XCTAssertEqual(lstat(path, &info), 0)
                XCTAssertEqual(info.st_mode & 0o777, 0o600)
            }
            XCTAssertThrowsError(try AgentControlStorage.applyMenuCommand("resume", at: path, until: .now))
            XCTAssertEqual(try AgentControlStorage.read(at: path)?.mode, .stopped)
        }
    }

    func testContentionDoesNotClearStopOrReopen() throws {
        try withDirectory { directory, path in
            try AgentControlStorage.applyMenuCommand("emergency-stop", at: path, until: .now + .seconds(1))
            try AgentControlStorage.latchStop(in: directory)
            try AgentControlStorage.withLock(at: path) {
                XCTAssertThrowsError(try AgentControlStorage.applyMenuCommand("loop-reset", at: path, until: .now + .seconds(1)))
                XCTAssertTrue(AgentControlStorage.requiresReset(in: directory))
            }
            for command in ["allow", "resume"] {
                XCTAssertThrowsError(try AgentControlStorage.applyMenuCommand(command, at: path, until: .now + .seconds(1)))
            }
            XCTAssertEqual(try AgentControlStorage.read(at: path)?.mode, .stopped)
            try AgentControlStorage.applyMenuCommand("loop-reset", at: path, until: .now + .seconds(1))
            XCTAssertEqual(try AgentControlStorage.read(at: path)?.mode, .open)
            XCTAssertFalse(AgentControlStorage.requiresReset(in: directory))
        }
    }

    func testCorruptOrUntrustedPathsAreNeverAnOpenSession() throws {
        try withDirectory { directory, path in
            let file = URL(fileURLWithPath: path)
            let corrupt = Data("{".utf8)
            try corrupt.write(to: file)
            for command in ["allow", "speed-fast"] {
                XCTAssertThrowsError(try AgentControlStorage.applyMenuCommand(command, at: path, until: .now + .seconds(1)))
                XCTAssertEqual(try Data(contentsOf: file), corrupt)
            }
            try AgentControlStorage.applyMenuCommand("deny", at: path, until: .now + .seconds(1))
            // Corrupt state has the same priority as a stop. A subsequent
            // Allow must not turn it into a one-shot confirmation.
            try AgentControlStorage.applyMenuCommand("allow", at: path, until: .now + .seconds(1))
            XCTAssertEqual(try AgentControlStorage.read(at: path)?.mode, .stopped)
            XCTAssertEqual(try AgentControlStorage.read(at: path)?.allowOnce, false)
            try AgentControlStorage.applyMenuCommand("resume", at: path, until: .now + .seconds(1))
            try AgentControlStorage.applyMenuCommand("deny", at: path, until: .now + .seconds(1))
            XCTAssertEqual(try AgentControlStorage.read(at: path)?.mode, .denied)
            let linkPath = directory + "/copy"
            XCTAssertEqual(link(path, linkPath), 0)
            XCTAssertThrowsError(try AgentControlStorage.read(at: path))
            XCTAssertEqual(unlink(path), 0)
            XCTAssertEqual(symlink(linkPath, path), 0)
            XCTAssertThrowsError(try AgentControlStorage.read(at: path))
            XCTAssertEqual(unlink(path), 0)
            XCTAssertEqual(mkfifo(path, 0o600), 0)
            XCTAssertThrowsError(try AgentControlStorage.read(at: path))
            XCTAssertEqual(try AgentControlStorage.read(at: linkPath)?.mode, .denied)
        }
    }

    func testFailedResetDoesNotResumeOrRemoveADirectory() throws {
        try withDirectory { directory, path in
            try AgentControlStorage.applyMenuCommand("takeover", at: path, until: .now + .seconds(1))
            let marker = directory + "/user-takeover.json"
            try FileManager.default.createDirectory(atPath: marker, withIntermediateDirectories: false)
            XCTAssertThrowsError(try AgentControlStorage.applyMenuCommand("loop-reset", at: path, until: .now + .seconds(1)))
            XCTAssertTrue(FileManager.default.fileExists(atPath: marker))
            XCTAssertTrue(AgentControlStorage.requiresReset(in: directory))
            XCTAssertEqual(try AgentControlStorage.read(at: path)?.mode, .takeover)
        }
    }

    func testFailedCommitPreservesAnEmergencyMarkerAndRemovesStagingFiles() throws {
        try withDirectory { directory, path in
            try AgentControlStorage.latchStop(in: directory)
            let marker = URL(fileURLWithPath: directory + "/user-takeover.json")
            let before = try Data(contentsOf: marker)
            XCTAssertThrowsError(try AgentControlStorage.commit(AgentControlRecord(), at: path, resetting: directory) {
                throw CancellationError()
            }) { XCTAssertTrue($0 is CancellationError) }
            XCTAssertEqual(try Data(contentsOf: marker), before)
            XCTAssertFalse(FileManager.default.fileExists(atPath: path))
            // An owned directory cannot be overwritten by rename(2).
            try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: false)
            XCTAssertThrowsError(try AgentControlStorage.applyMenuCommand("loop-reset", at: path, until: .now + .seconds(1)))
            XCTAssertTrue(AgentControlStorage.requiresReset(in: directory))
            let files = try FileManager.default.contentsOfDirectory(atPath: directory)
            XCTAssertFalse(files.contains { $0.hasPrefix(".xyzlcu-record-") })
        }
    }

    func testCancellationWhileWaitingNeverRunsTheMutation() throws {
        try withDirectory { _, path in
            var calls = 0
            try AgentControlStorage.withLock(at: path) {
                XCTAssertThrowsError(try AgentControlStorage.withLock(at: path, checkpoint: {
                    calls += 1
                    if calls == 3 { throw CancellationError() }
                }) {
                    XCTFail("Entered the lock after cancellation")
                }) { XCTAssertTrue($0 is CancellationError) }
            }
            XCTAssertEqual(calls, 3)
            XCTAssertNil(try AgentControlStorage.read(at: path))
        }
    }
}
#endif
