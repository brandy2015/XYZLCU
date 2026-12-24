import Foundation

/// Six-stage per-command latency. Stages that did not run stay nil and print as "-".
/// Names follow the absorbed-upgrade contract: observe, transport, dispatch,
/// appResponse, verify, total.
public enum LatencyTelemetry {
    public static let schema = "xyzlcu-latency-v1"
    public static let stages = ["observe", "transport", "dispatch", "appResponse", "verify", "total"]

    public struct Sample: Equatable, Sendable {
        public var command: String
        public var observeMs: Double?
        public var transportMs: Double?
        public var dispatchMs: Double?
        public var appResponseMs: Double?
        public var verifyMs: Double?
        public var totalMs: Double?

        public init(command: String, observeMs: Double? = nil, transportMs: Double? = nil,
                    dispatchMs: Double? = nil, appResponseMs: Double? = nil,
                    verifyMs: Double? = nil, totalMs: Double? = nil) {
            self.command = command
            self.observeMs = observeMs
            self.transportMs = transportMs
            self.dispatchMs = dispatchMs
            self.appResponseMs = appResponseMs
            self.verifyMs = verifyMs
            self.totalMs = totalMs
        }

        public var clocks: [String: Double?] {
            [
                "observe": observeMs,
                "transport": transportMs,
                "dispatch": dispatchMs,
                "appResponse": appResponseMs,
                "verify": verifyMs,
                "total": totalMs,
            ]
        }
    }

    public static func milliseconds(from start: Double?, to end: Double?) -> Double? {
        guard let start, let end, start.isFinite, end.isFinite, end >= start else { return nil }
        return (end - start) * 1000
    }

    public static func percentile(_ values: [Double], _ p: Double) -> Double? {
        let clean = values.filter(\.isFinite).sorted()
        guard !clean.isEmpty, p.isFinite else { return nil }
        if clean.count == 1 { return clean[0] }
        let clamped = min(1, max(0, p))
        let idx = clamped * Double(clean.count - 1)
        let lo = Int(idx.rounded(.down))
        let hi = min(clean.count - 1, lo + 1)
        let frac = idx - Double(lo)
        return clean[lo] + (clean[hi] - clean[lo]) * frac
    }

    public struct Aggregate: Equatable, Sendable {
        public var count: Int
        public var p50: [String: Double]
        public var p95: [String: Double]
    }

    public static func aggregate(_ samples: [Sample]) -> Aggregate {
        var p50: [String: Double] = [:]
        var p95: [String: Double] = [:]
        for stage in stages {
            let values = samples.compactMap { $0.clocks[stage] ?? nil }
            if let v = percentile(values, 0.50) { p50[stage] = v }
            if let v = percentile(values, 0.95) { p95[stage] = v }
        }
        return Aggregate(count: samples.count, p50: p50, p95: p95)
    }

    public static func formatMs(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "-" }
        return String(format: "%.0f", value)
    }

    public static func formatRow(_ sample: Sample) -> String {
        let cols = stages.map { formatMs(sample.clocks[$0] ?? nil) }
        let name = sample.command.isEmpty ? "-" : sample.command
        return ([name] + cols).joined(separator: "\t")
    }

    public static func formatTable(_ samples: [Sample]) -> String {
        var lines = [(["command"] + stages).joined(separator: "\t")]
        for sample in samples { lines.append(formatRow(sample)) }
        let agg = aggregate(samples)
        if agg.count > 0 {
            lines.append((["p50"] + stages.map { formatMs(agg.p50[$0]) }).joined(separator: "\t"))
            lines.append((["p95"] + stages.map { formatMs(agg.p95[$0]) }).joined(separator: "\t"))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public static func parseJSONL(_ text: String) -> [Sample] {
        var out: [Sample] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty,
                  let data = trimmed.data(using: .utf8),
                  let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
            let command = (obj["command"] as? String) ?? (obj["verb"] as? String) ?? ""
            func num(_ key: String) -> Double? {
                if let d = obj[key] as? Double { return d }
                if let n = obj[key] as? NSNumber { return n.doubleValue }
                if let clocks = obj["clocks"] as? [String: Any] {
                    if let d = clocks[key] as? Double { return d }
                    if let n = clocks[key] as? NSNumber { return n.doubleValue }
                }
                return nil
            }
            out.append(Sample(command: command,
                              observeMs: num("observe") ?? num("observeMs"),
                              transportMs: num("transport") ?? num("transportMs"),
                              dispatchMs: num("dispatch") ?? num("dispatchMs"),
                              appResponseMs: num("appResponse") ?? num("appResponseMs"),
                              verifyMs: num("verify") ?? num("verifyMs"),
                              totalMs: num("total") ?? num("totalMs")))
        }
        return out
    }

    public static func jsonObject(_ sample: Sample) -> [String: Any] {
        var o: [String: Any] = ["schema": schema, "command": sample.command]
        for stage in stages {
            if let v = sample.clocks[stage] ?? nil { o[stage] = v }
        }
        return o
    }
}
