import Foundation

@main
@MainActor
struct SafariStateReadPolicyTests {
    private static let transient = NSError(domain: "SFErrorDomain", code: 1)
    private static let other = NSError(domain: "SFErrorDomain", code: 2)

    static func main() async {
        var passed = 0
        func check(_ name: String, _ condition: Bool) {
            precondition(condition, name)
            passed += 1
            print("PASS", name)
        }

        var calls = 0
        var sleeps: [UInt64] = []
        var result = await SafariStateReadPolicy.read(query: {
            calls += 1
            return true
        }, pause: { sleeps.append($0) })
        check("enabled success has exactly one query",
              result.enabled == true && result.attempts == 1 && calls == 1 && sleeps.isEmpty)

        calls = 0
        sleeps = []
        result = await SafariStateReadPolicy.read(query: {
            calls += 1
            return false
        }, pause: { sleeps.append($0) })
        check("disabled is authoritative and is never retried",
              result.enabled == false && result.attempts == 1 && calls == 1 && sleeps.isEmpty)

        calls = 0
        sleeps = []
        result = await SafariStateReadPolicy.read(query: {
            calls += 1
            if calls < 3 { throw transient }
            return true
        }, pause: { sleeps.append($0) })
        check("transient discovery can recover through bounded reads",
              result.enabled == true && result.attempts == 3 && calls == 3 &&
              sleeps == [150_000_000, 300_000_000])

        calls = 0
        sleeps = []
        result = await SafariStateReadPolicy.read(query: {
            calls += 1
            throw other
        }, pause: { sleeps.append($0) })
        check("unrelated system errors are not retried",
              result.enabled == nil && result.attempts == 1 && calls == 1 &&
              result.failure?.code == 2 && sleeps.isEmpty)

        calls = 0
        sleeps = []
        result = await SafariStateReadPolicy.read(query: {
            calls += 1
            throw transient
        }, pause: { sleeps.append($0) })
        check("exhaustion remains unknown after exactly four reads",
              result.enabled == nil && result.attempts == 4 && calls == 4 &&
              result.failure?.domain == "SFErrorDomain" && result.failure?.code == 1 &&
              sleeps == [150_000_000, 300_000_000, 600_000_000])

        calls = 0
        result = await SafariStateReadPolicy.read(query: {
            calls += 1
            throw transient
        }, pause: { _ in throw CancellationError() })
        check("cancelled wait stops future reads",
              result.enabled == nil && result.attempts == 1 && calls == 1 &&
              result.failure?.domain == "XYZLCUStateReadCancelled")

        calls = 0
        result = await SafariStateReadPolicy.read(query: {
            calls += 1
            return true
        }, shouldContinue: { false })
        check("closed command performs no query",
              result.enabled == nil && result.attempts == 0 && calls == 0)

        calls = 0
        var open = true
        result = await SafariStateReadPolicy.read(query: {
            calls += 1
            open = false
            return true
        }, shouldContinue: { open })
        check("late success cannot reopen a closed command",
              result.enabled == nil && result.attempts == 1 && calls == 1)

        precondition(passed == 8)
        print("SAFARI_STATE_READ_POLICY_RESULT", passed)
    }
}
