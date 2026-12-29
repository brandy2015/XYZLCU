import XCTest
@testable import IdentityProof

final class ReplayInputPolicyTests: XCTestCase {
    private typealias Policy = ReplayInputPolicy
    private enum Interrupted: Error { case timeout, denied, failedRelease }
    private let down = #"{"type":"leftMouseDown","t":10,"x":1,"y":2,"button":0,"clicks":1}"#
    private let drag = #"{"type":"leftMouseDragged","t":20,"x":3,"y":4,"button":0,"clicks":1}"#
    private let up = #"{"type":"leftMouseUp","t":31,"x":5,"y":6,"button":0,"clicks":1}"#
    private let key = #"{"type":"keyDown","t":13,"keycode":1,"chars":"a","flags":0}"#
    private let repeated = #"{"type":"keyDown","t":14,"keycode":1,"repeat":true,"chars":"a"}"#
    private let keyUp = #"{"type":"keyUp","t":18,"keycode":1,"flags":0}"#

    private func plan(_ lines: [String], speed: Double = 1, noKeys: Bool = false) throws -> [Policy.Event] {
        try Policy.plan(lines.joined(separator: "\n"), speed: speed, noKeys: noKeys)
    }

    func testRecordingFormatAndNoKeys() throws {
        let lines = [#"{"kind":"header","xyzlcu":"test"}"#, down, key, keyUp, drag, up]
        let all = try plan(lines, speed: 2)
        XCTAssertEqual(all.map(\.dueMs), [5, 6, 9, 10, 15])
        XCTAssertEqual(all[1].chars, "a")
        XCTAssertEqual(try plan(lines, noKeys: true).map(\.action), [.down, .drag, .up])
        XCTAssertTrue(try plan([key], noKeys: true).isEmpty)
    }

    func testBrokenAndRepeatedKeysAreValidatedBeforeAnyPlayback() throws {
        let wrong = #"{"type":"keyUp","t":17,"keycode":11}"#
        for rows in [[key], [keyUp], [key, key, keyUp], [repeated, keyUp], [key, wrong],
                     [key, keyUp, keyUp], [down, key, drag, up], [key, repeated]] {
            XCTAssertThrowsError(try plan(rows)) { error in
                guard case Policy.Failure.unbalancedKey = error else { return XCTFail("Unexpected \(error)") }
            }
        }
        XCTAssertEqual(try plan([key, repeated, keyUp]).map(\.isRepeat), [false, true, false])
        XCTAssertEqual(try plan([down, key, up], noKeys: true).map(\.action), [.down, .up])
        let flags = #"{"type":"flagsChanged","t":11,"keycode":56,"flags":131072}"#
        XCTAssertEqual(try plan([flags, key, keyUp]).map(\.name), ["flagsChanged", "keyDown", "keyUp"])
    }

    func testTimeoutReleasesOnlyPostedKeysOnceInReverseOrder() throws {
        let second = #"{"type":"keyDown","t":15,"keycode":11,"chars":"b"}"#
        let secondUp = #"{"type":"keyUp","t":16,"keycode":11}"#
        let events = try plan([key, repeated, second, secondUp, keyUp])
        for (stop, expected) in [(13, [UInt16]()), (14, [1]), (15, [1]), (16, [11, 1]), (18, [11, 1])] {
            var releases: [UInt16] = []
            XCTAssertThrowsError(try Policy.dispatch(events, wait: { if $0 == stop { throw Interrupted.timeout } },
                send: { event, _ in
                    if event.isRelease {
                        XCTAssertNil(event.chars)
                        XCTAssertFalse(event.isRepeat)
                        releases.append(event.keycode)
                    }
                }, mayReleaseAfter: { $0 as? Interrupted == .timeout }, release: { _, _ in XCTFail() })) {
                    XCTAssertEqual($0 as? Interrupted, .timeout)
                }
            XCTAssertEqual(releases, expected)
        }
    }

    func testConcurrentMouseHoldIsPreservedDuringWaitAndPairedRelease() throws {
        let right = #"{"type":"rightMouseDown","x":3,"y":2,"t":11,"button":1}"#
        let rightUp = #"{"type":"rightMouseUp","x":4,"y":2,"t":15,"button":1}"#
        let events = try plan([down, right, key, rightUp, keyUp, up])
        var samples = [Set<UInt32>]()
        var releases = [Set<UInt32>]()
        var sent = [String]()
        XCTAssertThrowsError(try Policy.dispatch(events, waitWhileHolding: { due, held in
            samples.append(held)
            if due == 15 { throw Interrupted.timeout }
        }, send: { event, buttons in
            sent.append(event.name)
            if event.isRelease { XCTAssertTrue(buttons.isEmpty) }
        }, mayReleaseAfter: { $0 as? Interrupted == .timeout }, releaseHeld: { button, last, owned in
            XCTAssertTrue(owned.contains(button))
            XCTAssertEqual(last.x, 3)
            releases.append(owned)
        }))
        XCTAssertEqual(samples, [[], [0], [0, 1], [0, 1]])
        XCTAssertEqual(releases, [[0, 1], [1]])
        XCTAssertEqual(sent, ["leftMouseDown", "rightMouseDown", "keyDown", "keyUp"])
    }

    func testInterruptedOrFailedKeyUpCannotCauseLaterInput() throws {
        let events = try plan([down, key, keyUp, up])
        for denial in [true, false] {
            var sent = [String]()
            XCTAssertThrowsError(try Policy.dispatch(events, wait: { due in
                if denial && due == 18 { throw Interrupted.denied }
            }, send: { event, _ in
                sent.append(event.name)
                if event.isRelease { throw Interrupted.failedRelease }
            }, mayReleaseAfter: { $0 as? Interrupted != .denied }, release: { _, _ in XCTFail() }))
            XCTAssertEqual(sent, denial ? ["leftMouseDown", "keyDown"] : ["leftMouseDown", "keyDown", "keyUp"])
        }
    }

    func testBrokenStreamsRefusedBeforeDispatch() {
        for rows in [[down], [drag, up], [down, down, up], [up], [down, "{}", up],
                     [down, "{", up], [down, up, up], [down, key, down, up],
                     [down, #"{"type":"rightMouseUp","t":12,"x":1,"y":2}"#],
                     [down, #"{"type":"leftMouseUp","t":12,"x":1,"y":2,"button":1}"#],
                     [down, #"{"kind":"header"}"#, up], [""], [#"{"kind":"header"}"#]] {
            XCTAssertThrowsError(try plan(rows))
        }
    }

    func testRejectsUnrepresentableOrMissingFields() {
        for row in [#"{"type":"mouseMoved","x":0,"y":false,"t":0}"#,
                    #"{"type":"mouseMoved","x":1,"t":1}"#,
                    #"{"type":"keyDown","t":1,"keycode":65536}"#,
                    #"{"type":"keyDown","t":1,"keycode":1,"flags":-1}"#,
                    #"{"type":"scrollWheel","x":1,"y":1,"t":1,"dy":2147483648}"#,
                    #"{"type":"mouseMoved","x":0,"y":0,"t":1e50}"#,
                    #"{"type":"mouseMoved","x":0,"y":0,"t":-1}"#] {
            XCTAssertThrowsError(try plan([row]))
        }
        for speed in [Double.nan, .infinity, 0, -1, .leastNonzeroMagnitude] {
            XCTAssertThrowsError(try plan([down, up], speed: speed))
        }
        XCTAssertThrowsError(try plan([key, down, up]))
    }

    func testIndependentButtonsAndStartChecks() throws {
        let events = try plan([down,
            #"{"type":"rightMouseDown","x":-4,"y":2,"t":10,"button":1}"#,
            #"{"type":"scrollWheel","x":-4,"y":2,"t":12,"dy":3}"#,
            #"{"type":"rightMouseUp","x":-4,"y":2,"t":15,"button":1}"#, drag, up])
        var ownership: [Set<UInt32>] = []
        try Policy.dispatch(events, wait: { _ in }, send: { _, held in ownership.append(held) },
                            mayReleaseAfter: { _ in true }, release: { _, _ in XCTFail() })
        XCTAssertEqual(ownership, [[], [0], [0, 1], [0], [0], []])
    }

    func testTimeoutDuringWaitReleasesAtLastSentCoordinateOnly() throws {
        let events = try plan([down, drag, up])
        for stop in [10, 20, 31] {
            var releases = [Double]()
            XCTAssertThrowsError(try Policy.dispatch(events, wait: { if $0 == stop { throw Interrupted.timeout } },
                send: { _, _ in }, mayReleaseAfter: { $0 as? Interrupted == .timeout },
                release: { button, event in
                    XCTAssertEqual(button, 0)
                    releases.append(event.x)
                })) { XCTAssertEqual($0 as? Interrupted, .timeout) }
            XCTAssertEqual(releases, stop == 10 ? [] : [stop == 20 ? 1 : 3])
        }
    }

    func testDenialAndFailedReleaseNeverPostAnotherEvent() throws {
        let events = try plan([down, drag, up])
        for stop in events {
            var attempted = 0
            XCTAssertThrowsError(try Policy.dispatch(events, wait: { _ in }, send: { event, _ in
                attempted += 1
                if event == stop { throw event.action == .up ? Interrupted.failedRelease : Interrupted.denied }
            }, mayReleaseAfter: { $0 as? Interrupted != .denied }, release: { _, _ in XCTFail() }))
            XCTAssertEqual(attempted, stop.action == .down ? 1 : stop.action == .drag ? 2 : 3)
        }
    }
}
