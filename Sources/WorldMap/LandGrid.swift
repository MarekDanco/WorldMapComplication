import CoreGraphics
import SwiftUI
import Foundation

extension LandMask {
    /// For each cell of a `dotCols`×`dotRows` grid over the map (`MapProjection`), row-major,
    /// north first: the share of the fine bitmap cells under it that are land, 0–255. Computed
    /// once per size: a grid means about 200,000 bitmap reads, far too slow to repeat for each of
    /// the 144 timeline entries ClockKit asks for (a blank complication on 2026-12-07).
    static func coverage(dotCols: Int, dotRows: Int) -> [UInt8] {
        let key = dotCols << 16 | dotRows
        cacheLock.lock()
        defer { cacheLock.unlock() }
        if let grid = cache[key] { return grid }
        let grid = makeCoverage(dotCols: dotCols, dotRows: dotRows)
        cache[key] = grid
        return grid
    }

    private static let cacheLock = NSLock()
    private static var cache: [Int: [UInt8]] = [:]

    private static func makeCoverage(dotCols: Int, dotRows: Int) -> [UInt8] {
        let bits = self.bits, cols = self.cols, rows = self.rows
        // The fine-cell row at the top edge of each dot row, and at the map's bottom edge.
        // Integer bounds split the fine cells between dots with no overlap or gap.
        let cellDegrees = (LandMask.latTop - LandMask.latBottom) / Double(rows)
        let edges = (0...dotRows).map { r -> Int in
            let lat = MapProjection.latitude(fraction: Double(r) / Double(dotRows))
            return min(rows, max(0, Int(((LandMask.latTop - lat) / cellDegrees).rounded())))
        }
        var out = [UInt8](repeating: 0, count: dotCols * dotRows)
        for r in 0..<dotRows {
            // Mercator rows span fewer degrees further north; on a very tall map one could get
            // less than a fine cell, so each takes at least one.
            let i0 = min(edges[r], rows - 1), i1 = max(edges[r + 1], i0 + 1)
            for c in 0..<dotCols {
                let j0 = c * cols / dotCols, j1 = (c + 1) * cols / dotCols
                var land = 0
                for i in i0..<i1 {
                    for j in j0..<j1 {
                        let k = i * cols + j
                        if bits[k >> 3] & (0x80 >> UInt8(k & 7)) != 0 { land += 1 }
                    }
                }
                let total = (i1 - i0) * (j1 - j0)
                out[r * dotCols + c] = UInt8((land * 255 + total / 2) / total)
            }
        }
        return out
    }
}

/// How latitudes map to rows: Mercator, cut at 72°N and 52°S. Its rows widen toward the poles,
/// so Europe is about half again as tall as on an equirectangular map and Africa is shorter
/// (picked by the user on 2026-12-14). Longitudes stay evenly spaced. The cut keeps all of
/// South America but Cape Horn, and drops the far Arctic islands and northern Greenland.
enum MapProjection {
    static let latTop = 72.0, latBottom = -52.0

    /// Mercator y of a latitude, in units of the equator's radius.
    private static func y(_ lat: Double) -> Double { log(tan(.pi / 4 + lat * .pi / 360)) }
    private static let yTop = y(latTop), yBottom = y(latBottom)

    /// How far down the map a latitude is: 0 at the top edge, 1 at the bottom. Latitudes
    /// outside the map are clamped to its edges.
    static func fraction(lat: Double) -> Double {
        (yTop - y(min(latTop, max(latBottom, lat)))) / (yTop - yBottom)
    }

    /// The latitude `fraction` of the way down the map: the inverse of `fraction(lat:)`.
    static func latitude(fraction: Double) -> Double {
        let y = yTop - fraction * (yTop - yBottom)
        return (2 * atan(exp(y)) - .pi / 2) * 180 / .pi
    }
}

/// Where the map sits in a canvas, in whole device pixels, so every pixel or dot is crisp and
/// evenly spaced. The map keeps one shape (the 44 mm complication's own, 342×108 px): when the
/// coordinates line takes some height, the map shrinks and is centred instead of flattening.
struct MapLayout {
    static let aspectWidth = 19, aspectHeight = 6  // 342:108

    /// Land cells across and down: pixels, or dots on the dotted map.
    let dotCols: Int
    let dotRows: Int
    /// Cell spacing and the map's top-left corner, in points; both are whole device pixels.
    let pitch: CGFloat
    let origin: CGPoint

    init(size: CGSize, scale: CGFloat, pitchPixels: Int) {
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
        origin = CGPoint(x: CGFloat((widthPx - dotCols * pitchPixels) / 2) / scale,
                         y: CGFloat((heightPx - dotRows * pitchPixels) / 2) / scale)
    }

    var width: CGFloat { CGFloat(dotCols) * pitch }
    var height: CGFloat { CGFloat(dotRows) * pitch }
    var rect: CGRect { CGRect(origin: origin, size: CGSize(width: width, height: height)) }

    /// Position on the map (`MapProjection`), clamped to its latitude range.
    func point(lat: Double, lon: Double) -> CGPoint {
        CGPoint(x: origin.x + CGFloat((lon + 180) / 360) * width,
                y: origin.y + CGFloat(MapProjection.fraction(lat: lat)) * height)
    }

    /// Where on the map the sun is lower than `altitude` degrees (at most 0), as one closed shape.
    /// On each meridian that part is a single stretch of latitudes (`Solar.darkArc`), clamped to
    /// the map; the shape runs west to east along their northern ends and back along their
    /// southern ends. Where a meridian has no such stretch, both ends meet and the shape pinches.
    /// `steps` matches the terminator curve, so its edge lies under the curve.
    func darkSide(of sun: Solar, below altitude: Double, steps: Int = 120) -> Path {
        var north = [CGPoint](), south = [CGPoint]()
        for i in 0...steps {
            let lon = -180 + 360 * Double(i) / Double(steps)
            let arc = sun.darkArc(lon: lon, below: altitude)
            north.append(point(lat: arc.centre + arc.halfWidth, lon: lon))
            south.append(point(lat: arc.centre - arc.halfWidth, lon: lon))
        }
        var path = Path()
        path.addLines(north + south.reversed())
        path.closeSubpath()
        return path
    }

    /// Where on the map the sun is higher than `altitude` degrees: the map minus `darkSide`.
    /// Fill it with the even-odd rule.
    func litSide(of sun: Solar, above altitude: Double) -> Path {
        var path = Path(rect)
        path.addPath(darkSide(of: sun, below: altitude))
        return path
    }
}

/// The land as one image the size of the map, in device pixels: white, opaque for full land.
/// With `dotPixels` equal to `pitchPixels`, every pixel is a cell and its opacity follows the
/// share of it that is land, which smooths the coastlines. With smaller dots, each cell that is
/// at least a third land gets a square dot centred on whole pixels (top-left when the gap is
/// odd): the earlier dotted map. Cached, so every timeline entry draws the same image.
enum LandImage {
    static func image(dotCols: Int, dotRows: Int, pitchPixels: Int, dotPixels: Int,
                      scale: CGFloat) -> Image? {
        let key = "\(dotCols) \(dotRows) \(pitchPixels) \(dotPixels) \(scale)"
        lock.lock()
        defer { lock.unlock() }
        if let image = cache[key] { return image }

        let pitch = max(pitchPixels, 1), dot = min(max(dotPixels, 1), pitch)
        let inset = (pitch - dot) / 2, solid = dot == pitch
        let width = dotCols * pitch, height = dotRows * pitch
        let coverage = LandMask.coverage(dotCols: dotCols, dotRows: dotRows)
        // Premultiplied RGBA, rows top first: white at opacity a is (a, a, a, a).
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for r in 0..<dotRows {
            for c in 0..<dotCols {
                let share = Int(coverage[r * dotCols + c])
                let a: UInt8 = solid ? UInt8(share) : share * 3 >= 255 ? 255 : 0
                guard a > 0 else { continue }
                for y in r * pitch + inset..<r * pitch + inset + dot {
                    for x in c * pitch + inset..<c * pitch + inset + dot {
                        let i = (y * width + x) * 4
                        pixels[i] = a; pixels[i + 1] = a; pixels[i + 2] = a; pixels[i + 3] = a
                    }
                }
            }
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(pixels) as CFData),
              let cg = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                               bytesPerRow: width * 4, space: space,
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: false,
                               intent: .defaultIntent)
        else { return nil }
        let image = Image(decorative: cg, scale: max(scale, 1)).interpolation(.none)
        cache[key] = image
        return image
    }

    private static let lock = NSLock()
    private static var cache: [String: Image] = [:]
}
