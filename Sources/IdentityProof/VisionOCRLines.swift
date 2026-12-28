import Foundation

/// Read-only grouping of nearby horizontal Vision observations. Joined
/// phrases do not participate in uniqueHit, locate, preview or input.
extension VisionOCRPolicy {
    public struct Line: Equatable, Sendable {
        public let block: Block
        /// Zero-based indices in the complete Vision result, before filtering.
        public let sourceIndices: [Int]

        public var object: [String: Any] {
            var value = block.object
            value["sourceIndices"] = sourceIndices
            return value
        }
    }

    public enum LineFailure: String, Error, Sendable {
        case incomplete = "OCR_LINES_INCOMPLETE"
        case invalidQuery = "OCR_LINES_INVALID_QUERY"
    }

    public static let maximumLineBytes = 65_536
    public static let maximumLineQueryBytes = 4_096

    public static func validLineQuery(_ query: String?) -> Bool {
        guard let query else { return true }
        return query.utf8.count <= maximumLineQueryBytes && !query.utf8.contains(0)
            && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !query.contains(where: \.isNewline)
    }

    public static func lineReceipt(blocks: [Block], languages: [String], privateMode: Bool, region: Region?,
                                   minConfidence: Double, query: String?, contains: Bool) throws -> [String: Any] {
        guard validLineQuery(query), !contains || query != nil else { throw LineFailure.invalidQuery }
        let lines = try groupedLines(blocks, minConfidence: minConfidence)
        let hits: [Line]
        if let query {
            hits = lines.filter { matches($0.block.text, query: query, contains: contains) }
            guard !hits.isEmpty else { throw Failure.noMatch }
        } else { hits = lines }
        var result = receipt(blocks: [], languages: languages, privateMode: privateMode, region: region)
        result["schema"] = "xyzlcu-vision-lines-v1"
        result["joinLines"] = true
        result["readOnly"] = true
        result["sourceCount"] = blocks.count
        result["count"] = hits.count
        result["blocks"] = hits.map(\.object)
        result["minConfidence"] = minConfidence
        if let query {
            result["query"] = query
            result["contains"] = contains
        }
        return result
    }

    /// Supply every recognized observation, including low-confidence ones.
    /// A filtered, overlapping or unsupported block is still a separator.
    public static func groupedLines(_ blocks: [Block], minConfidence: Double) throws -> [Line] {
        guard blocks.count <= maxBlocks, minConfidence.isFinite, (0...1).contains(minConfidence) else {
            throw LineFailure.incomplete
        }
        guard let first = blocks.first else { return [] }
        let dx = first.global.x - first.window.x, dy = first.global.y - first.window.y
        var remaining = maximumLineBytes
        var words: [String] = [], eligible: [Bool] = []
        for block in blocks {
            let size = block.text.utf8.count
            let a = block.window, b = block.global
            guard size <= remaining, !block.text.utf8.contains(0),
                  block.confidence.isFinite, (0...1).contains(block.confidence),
                  a.validLineBox, b.validLineBox, a.w == b.w, a.h == b.h,
                  abs((b.x - a.x) - dx) < 0.0001, abs((b.y - a.y) - dy) < 0.0001 else {
                throw LineFailure.incomplete
            }
            remaining -= size
            let word = block.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !word.isEmpty else { throw LineFailure.incomplete }
            words.append(word)
            eligible.append(!block.text.contains(where: \.isNewline) && horizontalText(word))
        }
        var left = Array(repeating: Neighbour(), count: blocks.count), right = left
        for i in blocks.indices {
            let a = blocks[i].window
            for j in blocks.indices where j > i {
                let b = blocks[j].window
                let overlap = min(a.y + a.h, b.y + b.h) - max(a.y, b.y)
                guard overlap >= 0.3 * min(a.h, b.h) else { continue }
                if b.x >= a.x + a.w {
                    let gap = b.x - (a.x + a.w)
                    right[i].consider(j, gap: gap)
                    left[j].consider(i, gap: gap)
                } else if a.x >= b.x + b.w {
                    let gap = a.x - (b.x + b.w)
                    left[i].consider(j, gap: gap)
                    right[j].consider(i, gap: gap)
                } else {
                    eligible[i] = false
                    eligible[j] = false
                }
            }
        }

        let ordered = blocks.indices.sorted {
            let a = blocks[$0].window, b = blocks[$1].window
            return (a.x, a.y, $0) < (b.x, b.y, $1)
        }
        var runs: [[Int]] = [], membership: [Int: Int] = [:]
        for i in ordered where blocks[i].confidence + 1e-9 >= minConfidence {
            let box = blocks[i].window
            if eligible[i], let neighbour = left[i].index, eligible[neighbour], right[neighbour].index == i,
               let group = membership[neighbour], runs[group].last == neighbour, let anchor = runs[group].first,
               left[i].gap <= 0.85 * min(box.h, blocks[neighbour].window.h),
               box.sameBaseline(as: blocks[neighbour].window), box.sameBaseline(as: blocks[anchor].window) {
                runs[group].append(i)
                membership[i] = group
            } else {
                membership[i] = runs.count
                runs.append([i])
            }
        }

        var lines: [Line] = []
        for indices in runs {
            guard let start = indices.first else { throw LineFailure.incomplete }
            var block = blocks[start]
            if indices.count > 1 { block.text = words[start] }
            for index in indices.dropFirst() {
                let next = blocks[index]
                block.text += separator(after: block.text, before: words[index]) + words[index]
                block.confidence = min(block.confidence, next.confidence)
                block.window = try block.window.including(next.window)
                block.global = try block.global.including(next.global)
            }
            lines.append(Line(block: block, sourceIndices: indices))
        }
        return lines.sorted {
            let a = $0.block.window, b = $1.block.window
            return (a.y, a.x, $0.sourceIndices[0]) < (b.y, b.x, $1.sourceIndices[0])
        }
    }
}

private extension VisionOCRPolicy {
    struct Neighbour {
        var index: Int?
        var gap = Double.infinity

        mutating func consider(_ candidate: Int, gap distance: Double) {
            if distance < gap {
                index = candidate
                gap = distance
            } else if distance == gap {
                index = nil
            }
        }
    }

    static func eastAsian(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3040...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF,
             0x20000...0x2FA1F, 0x30000...0x323AF: return true
        default: return false
        }
    }

    // Keep unsupported writing systems and directional controls separate.
    // Preserve their original Vision strings, including right-to-left text.
    static func horizontalText(_ text: String) -> Bool {
        text.unicodeScalars.allSatisfy { scalar in
            switch scalar.value {
            case 0x20...0x7E, 0xA0...0x2AF, 0x300...0x52F, 0x1E00...0x1EFF,
                 0x2010...0x2027, 0x20A0...0x20CF, 0x3000...0x303F, 0xFF01...0xFF60: return true
            default: return eastAsian(scalar)
            }
        }
    }

    static func separator(after a: String, before b: String) -> String {
        guard let end = a.unicodeScalars.last, let start = b.unicodeScalars.first else { return "" }
        if eastAsian(end) && eastAsian(start) { return "" }
        if "([«“‘（《【「『".unicodeScalars.contains(end)
            || ")]»”’.,:;!?%…，。！？、：；）》】」』".unicodeScalars.contains(start) { return "" }
        if "，。！？、：；）》】」』".unicodeScalars.contains(end) && eastAsian(start) { return "" }
        return " "
    }
}

private extension VisionOCRPolicy.Box {
    var validLineBox: Bool {
        x.isFinite && y.isFinite && w > 0 && h > 0 && (x + w).isFinite && (y + h).isFinite
            && x + w > x && y + h > y
    }

    func sameBaseline(as b: Self) -> Bool {
        let height = min(h, b.h)
        return height >= 0.65 * max(h, b.h) && abs(centerY - b.centerY) <= 0.30 * height
    }

    func including(_ b: Self) throws -> Self {
        let x0 = min(x, b.x), y0 = min(y, b.y)
        let joined = Self(x: x0, y: y0, w: max(x + w, b.x + b.w) - x0, h: max(y + h, b.y + b.h) - y0)
        guard joined.validLineBox else { throw VisionOCRPolicy.LineFailure.incomplete }
        return joined
    }
}
