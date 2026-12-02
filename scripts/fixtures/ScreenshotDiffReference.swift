// Reference diffRects from XYZLCU 0.8.1, also used in 0.10.0.
// The synthetic benchmark compiles it with the matching production Pixels layout.
func diffRects(_ a: Pixels, _ b: Pixels, tile: Int = 32) -> (rects: [CGRect], changedTiles: Int, totalTiles: Int) {
    let w = b.w, h = b.h, tw = (w + tile - 1) / tile, th = (h + tile - 1) / tile
    var grid = [Bool](repeating: false, count: tw * th)
    grid.withUnsafeMutableBufferPointer { g in
        DispatchQueue.concurrentPerform(iterations: th) { ty in
            let y0 = ty * tile, y1 = min(h, y0 + tile)
            for tx in 0..<tw {
                let x0 = tx * tile, n = (min(w, x0 + tile) - x0) * 4
                for y in y0..<y1 where memcmp(a.p + y * a.bpr + x0 * 4, b.p + y * b.bpr + x0 * 4, n) != 0 { g[ty * tw + tx] = true; break }
            }
        }
    }
    var seen = [Bool](repeating: false, count: tw * th)
    var rects: [CGRect] = []; var changed = 0
    for start in 0..<(tw * th) where grid[start] && !seen[start] {
        var stack = [start]; seen[start] = true
        var minX = tw, minY = th, maxX = 0, maxY = 0
        while let c = stack.popLast() {
            changed += 1
            let cx = c % tw, cy = c / tw
            minX = min(minX, cx); maxX = max(maxX, cx); minY = min(minY, cy); maxY = max(maxY, cy)
            for dy in -1...1 { for dx in -1...1 {
                let nx = cx + dx, ny = cy + dy
                if nx < 0 || ny < 0 || nx >= tw || ny >= th { continue }
                let k = ny * tw + nx
                if grid[k] && !seen[k] { seen[k] = true; stack.append(k) }
            } }
        }
        rects.append(CGRect(x: minX * tile, y: minY * tile, width: min(w, (maxX + 1) * tile) - minX * tile, height: min(h, (maxY + 1) * tile) - minY * tile))
    }
    if rects.count > 12 { rects = [rects.dropFirst().reduce(rects[0]) { $0.union($1) }] }
    return (rects.sorted { $0.minY == $1.minY ? $0.minX < $1.minX : $0.minY < $1.minY }, changed, tw * th)
}
