import XCTest
@testable import IdentityProof

final class AgentSessionPolicyTests: XCTestCase {
    func testNameCannotTraverseOrAliasOtherSession() {
        for name in ["safari", "agent-01", "xcode_2", "0", String(repeating: "a", count: 24)] {
            XCTAssertTrue(AgentSessionPolicy.validName(name), name)
        }
        for name in ["", ".", "..", "../safari", "a/b", "a\\b", "A", "中文", "-a", "_a", "a b", "a\n", String(repeating: "a", count: 25)] {
            XCTAssertFalse(AgentSessionPolicy.validName(name), name)
        }
    }

    func testForegroundAndUnknownIdentityFailClosed() {
        XCTAssertTrue(AgentSessionPolicy.permitsBackgroundMutation(targetPID: 10, frontPID: 20))
        XCTAssertFalse(AgentSessionPolicy.permitsBackgroundMutation(targetPID: 10, frontPID: 10))
        XCTAssertFalse(AgentSessionPolicy.permitsBackgroundMutation(targetPID: 10, frontPID: -1))
        XCTAssertFalse(AgentSessionPolicy.permitsBackgroundMutation(targetPID: 0, frontPID: 20))
    }

    func testOnlyExplicitWindowAXCommandsArePermitted() {
        for command in ["focus", "observe", "set-text", "press", "select", "file-panel", "scroll-to", "bench"] {
            XCTAssertTrue(AgentSessionPolicy.permitsCommand(command), command)
        }
        for command in ["key", "type", "click", "move", "drag", "activate", "menu", "record", "replay", "lock", "unlock", "open", "bind-window", "serve", "request", "__ax-press"] {
            XCTAssertFalse(AgentSessionPolicy.permitsCommand(command), command)
        }
        for flag in ["--allow-global", "--allow-foreground", "--no-lock", "--unsafe", "--double", "--right", "--assurance"] {
            XCTAssertTrue(AgentSessionPolicy.forbiddenFlags.contains(flag), flag)
        }
    }
}
