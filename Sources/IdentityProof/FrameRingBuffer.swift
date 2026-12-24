import Foundation

/// Window or display rectangle stored with a live frame. Coordinates are
/// global points. `windowId` / `displayId` are optional identifiers.
public struct LiveFrameBounds: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var w: Double
    public var h: Double
    public var windowId: Int?
    public var displayId: Int?

    public init(x: Double, y: Double, w: Double, h: Double, windowId: Int? = nil, displayId: Int? = nil) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
        self.windowId = windowId
        self.displayId = displayId
    }

    public var object: [String: Any] {
        var result: [String: Any] = ["x": x, "y": y, "w": w, "h": h]
        if let windowId { result["windowId"] = windowId }
        if let displayId { result["displayId"] = displayId }
        return result
    }
}

/// One in-memory JPEG frame plus capture metadata. Pixel bytes stay in RAM.
public struct LiveFrameRecord: Equatable, Sendable {
    public var sequence: UInt64
    public var timestampMs: Int64
    public var jpeg: Data
    public var width: Int
    public var height: Int
    public var bounds: LiveFrameBounds
    public var hash: UInt64
    public var skippedIdentical: Int

    public init(sequence: UInt64, timestampMs: Int64, jpeg: Data, width: Int, height: Int,
                bounds: LiveFrameBounds, hash: UInt64, skippedIdentical: Int = 0) {
        self.sequence = sequence
        self.timestampMs = timestampMs
        self.jpeg = jpeg
        self.width = width
        self.height = height
        self.bounds = bounds
        self.hash = hash
        self.skippedIdentical = skippedIdentical
    }

    public var metadata: [String: Any] {
        [
            "sequence": sequence,
            "timestampMs": timestampMs,
            "width": width,
            "height": height,
            "bytes": jpeg.count,
            "hash": String(hash, radix: 16),
            "skippedIdentical": skippedIdentical,
            "bounds": bounds.object,
            "format": "jpeg",
        ]
    }
}

/// Thread-safe ring of the latest live frames. Readers copy the latest
/// record; writers never block on disk. Capacity is clamped to 2...32.
public final class FrameRingBuffer: @unchecked Sendable {
    public let capacity: Int
    private let lock = NSLock()
    private var slots: [LiveFrameRecord] = []
    private var nextSequence: UInt64 = 1
    private var skippedIdentical: Int = 0
    private var published: Int = 0

    public init(capacity: Int = 8) {
        self.capacity = min(32, max(2, capacity))
        slots.reserveCapacity(self.capacity)
    }

    /// Next sequence number that `push` will assign.
    public func peekSequence() -> UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return nextSequence
    }

    @discardableResult
    public func push(jpeg: Data, width: Int, height: Int, bounds: LiveFrameBounds,
                     hash: UInt64, timestampMs: Int64, skippedIdentical: Int = 0) -> LiveFrameRecord {
        lock.lock()
        let record = LiveFrameRecord(
            sequence: nextSequence,
            timestampMs: timestampMs,
            jpeg: jpeg,
            width: width,
            height: height,
            bounds: bounds,
            hash: hash,
            skippedIdentical: skippedIdentical
        )
        nextSequence += 1
        published += 1
        self.skippedIdentical += max(0, skippedIdentical)
        if slots.count == capacity { slots.removeFirst() }
        slots.append(record)
        lock.unlock()
        return record
    }

    /// Record that a captured frame matched the previous hash and was not stored.
    public func noteSkippedIdentical() {
        lock.lock()
        skippedIdentical += 1
        lock.unlock()
    }

    public func latest() -> LiveFrameRecord? {
        lock.lock()
        defer { lock.unlock() }
        return slots.last
    }

    public func frame(sequence: UInt64) -> LiveFrameRecord? {
        lock.lock()
        defer { lock.unlock() }
        return slots.first { $0.sequence == sequence }
    }

    public func snapshot() -> [LiveFrameRecord] {
        lock.lock()
        defer { lock.unlock() }
        return slots
    }

    public struct Status: Equatable, Sendable {
        public var count: Int
        public var capacity: Int
        public var latestSequence: UInt64?
        public var latestTimestampMs: Int64?
        public var published: Int
        public var skippedIdentical: Int
        public var latestBytes: Int
    }

    public func status() -> Status {
        lock.lock()
        defer { lock.unlock() }
        return Status(
            count: slots.count,
            capacity: capacity,
            latestSequence: slots.last?.sequence,
            latestTimestampMs: slots.last?.timestampMs,
            published: published,
            skippedIdentical: skippedIdentical,
            latestBytes: slots.last?.jpeg.count ?? 0
        )
    }

    public func reset() {
        lock.lock()
        slots.removeAll(keepingCapacity: true)
        nextSequence = 1
        skippedIdentical = 0
        published = 0
        lock.unlock()
    }
}
