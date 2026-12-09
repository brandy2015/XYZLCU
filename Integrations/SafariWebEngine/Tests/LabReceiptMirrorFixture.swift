import Foundation
import Darwin

/// Owned temporary-directory fixture. The production CLI has no path option.
@main
struct LabReceiptMirrorFixture {
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 4, args[2] == "publish" || args[2] == "lookup" else { exit(2) }
        let store = LabReceiptStore(root: URL(fileURLWithPath: args[1], isDirectory: true))
        let result: [String: Any]
        do {
            if args[2] == "lookup" {
                if let record = try store.lookup(args[3]) {
                    result = ["code": "FOUND", "record": try record.object()]
                } else {
                    result = ["code": "NOT_FOUND"]
                }
            } else {
                guard let data = Data(base64Encoded: args[3]),
                      let record = LabReceiptRecord.parse(try JSONSerialization.jsonObject(with: data)) else {
                    print("{\"code\":\"INVALID\"}")
                    return
                }
                result = ["code": try store.publish(record).rawValue]
            }
        } catch LabReceiptStore.Failure.conflict {
            result = ["code": "CONFLICT"]
        } catch LabReceiptStore.Failure.contention {
            result = ["code": "CONTENTION"]
        } catch {
            result = ["code": "UNAVAILABLE"]
        }
        let encoded = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
        guard let text = String(data: encoded, encoding: .utf8) else { exit(1) }
        print(text)
    }
}
