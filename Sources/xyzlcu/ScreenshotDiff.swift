import Darwin
import Dispatch

/// Marks changed tiles in two equally sized, tightly packed RGBX snapshots.
func screenshotChangedTiles(previous: UnsafeRawPointer, current: UnsafeRawPointer,
                            width: Int, height: Int, tile: Int) -> [Bool] {
    let columns = (width + tile - 1) / tile
    let bands = (height + tile - 1) / tile
    let stride = width * 4
    var changed = [Bool](repeating: false, count: columns * bands)
    changed.withUnsafeMutableBufferPointer { flags in
        DispatchQueue.concurrentPerform(iterations: bands) { band in
            let firstRow = band * tile
            let endRow = min(height, firstRow + tile)
            let start = firstRow * stride
            let length = (endRow - firstRow) * stride
            // Most of a desktop frame is unchanged. Compare contiguous strips
            // before looking at individual tiles, keeping reads in scanline order.
            guard memcmp(previous + start, current + start, length) != 0 else { return }
            let firstFlag = band * columns
            var remaining = columns
            for y in firstRow..<endRow {
                let a = previous + y * stride, b = current + y * stride
                if memcmp(a, b, stride) == 0 { continue }
                for column in 0..<columns where !flags[firstFlag + column] {
                    let x = column * tile
                    let count = min(tile, width - x) * 4
                    if memcmp(a + x * 4, b + x * 4, count) != 0 {
                        flags[firstFlag + column] = true
                        remaining -= 1
                    }
                }
                if remaining == 0 { return }
            }
        }
    }
    return changed
}
