import CoreGraphics
import Foundation

extension LandMask {
    /// Land or sea for each dot of a `dotCols`×`dotRows` grid over the whole mask, row-major,
    /// north first. Computed once per size: building a grid means about 200,000 bitmap reads,
    /// far too slow to repeat for each of the 144 timeline entries ClockKit asks for (a blank
    /// complication on 2026-12-07).
    static func grid(dotCols: Int, dotRows: Int) -> [Bool] {
        let key = dotCols << 16 | dotRows
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let grid = cache[key] { return grid }
        let grid = makeGrid(dotCols: dotCols, dotRows: dotRows)
        cache[key] = grid
        return grid
    }

    private static let cacheLock = NSLock()
    private static var cache: [Int: [Bool]] = [:]

    /// A dot is land when at least a quarter of the fine cells under it are, so small islands
    /// like Britain and Japan survive.
    private static func makeGrid(dotCols: Int, dotRows: Int) -> [Bool] {
        let bits = self.bits, cols = self.cols, rows = self.rows
        var out = [Bool](repeating: false, count: dotCols * dotRows)
        for r in 0..<dotRows {
            // Integer bounds split the fine cells between dots with no overlap or gap.
            let i0 = r * rows / dotRows, i1 = (r + 1) * rows / dotRows
            for c in 0..<dotCols {
                let j0 = c * cols / dotCols, j1 = (c + 1) * cols / dotCols
                var land = 0
                for i in i0..<i1 {
                    for j in j0..<j1 {
                        let k = i * cols + j
                        if bits[k >> 3] & (0x80 >> UInt8(k & 7)) != 0 { land += 1 }
                    }
                }
                out[r * dotCols + c] = land * 4 >= (i1 - i0) * (j1 - j0)
            }
        }
        return out
    }
}

/// Where the dot map sits in a canvas, in whole device pixels, so every dot is crisp and
/// evenly spaced. The map keeps one shape (the 44 mm complication's own, 342×108 px): when the
/// coordinates line takes some height, the map shrinks and is centred instead of flattening.
struct MapLayout {
    static let aspectWidth = 19, aspectHeight = 6  // 342:108

    let dotCols: Int
    let dotRows: Int
    /// Dot spacing and size, the dot's inset in its cell, and the map's top-left corner, in
    /// points; all are whole device pixels.
    let pitch: CGFloat
    let dotSize: CGFloat
    let inset: CGFloat
    let origin: CGPoint

    init(size: CGSize, scale: CGFloat, pitchPixels: Int, dotPixels: Int) {
        let scale = max(scale, 1)
        let widthPx = Int(size.width * scale), heightPx = Int(size.height * scale)
        var rows = heightPx / pitchPixels
        var cols = rows * Self.aspectWidth / Self.aspectHeight
        if cols * pitchPixels > widthPx {
            cols = widthPx / pitchPixels
            rows = cols * Self.aspectHeight / Self.aspectWidth
        }
        dotCols = max(cols, 1)
        dotRows = max(rows, 1)
        pitch = CGFloat(pitchPixels) / scale
        dotSize = CGFloat(dotPixels) / scale
        inset = CGFloat((pitchPixels - dotPixels) / 2) / scale
        origin = CGPoint(x: CGFloat((widthPx - dotCols * pitchPixels) / 2) / scale,
                         y: CGFloat((heightPx - dotRows * pitchPixels) / 2) / scale)
    }

    var width: CGFloat { CGFloat(dotCols) * pitch }
    var height: CGFloat { CGFloat(dotRows) * pitch }

    /// Equirectangular position on the map, clamped to its latitude range.
    func point(lat: Double, lon: Double) -> CGPoint {
        let top = LandMask.latTop, bottom = LandMask.latBottom
        let lat = min(top, max(bottom, lat))
        return CGPoint(x: origin.x + CGFloat((lon + 180) / 360) * width,
                       y: origin.y + CGFloat((top - lat) / (top - bottom)) * height)
    }

    /// The top-left corner of a dot.
    func dotOrigin(col: Int, row: Int) -> CGPoint {
        CGPoint(x: origin.x + CGFloat(col) * pitch + inset,
                y: origin.y + CGFloat(row) * pitch + inset)
    }
}
