import Foundation

@main
struct LabNativeRequestFixture {
    static func main() throws {
        while let line = readLine() {
            let result: [String: Any]
            if let request = LabNativeRequest.parse(base64: line) {
                result = [
                    "accepted": true,
                    "normalized": request.json,
                    "messageName": request.operation.messageName,
                    "receipts": LabNativeRequest.Outcome.allCases.map { request.receipt($0) }
                ]
            } else {
                result = ["accepted": false]
            }
            let data = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])
            guard let json = String(data: data, encoding: .utf8) else { exit(1) }
            print(json)
        }
    }
}
