import ClockKit
import SwiftUI

/// Dotted world map with live day/night shading, the terminator curve
/// and a marker for the saved location. Draws at any size.
struct WorldMapView: View {
    let date: Date
    var marker: (lat: Double, lon: Double)?
    var caption: String? = nil

    // Close to Apple's World Clock complication: white land dots at these opacities.
    var dayAlpha = 0.85
    var twilightAlpha = 0.45
    var nightAlpha = 0.18
    var curve = Color.orange

    /// Dot spacing and dot size in device pixels (a Series 5 has 2 pixels per point). Whole
    /// pixels keep every dot crisp and evenly spaced; with fractions, some dots smear over two.
    var dotPitchPixels = 3
    var dotPixels = 2

    @Environment(\.complicationRenderingMode) private var renderingMode
    @Environment(\.displayScale) private var displayScale

    /// On a tinted face (one colour picked in the face editor) watchOS greys the whole
    /// view, then paints the parts marked `complicationForeground()` in the face colour,
    /// scaled by their brightness. White keeps that colour at full strength; orange
    /// would come out at about 60 %.
    private var accent: Color { renderingMode == .tinted ? .white : curve }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let caption {
                Text(caption)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .complicationForeground()
            }
            // Two layers, so only the curve and marker take the face colour;
            // the land dots stay grey and keep showing day and night by brightness.
            ZStack {
                Canvas { ctx, size in drawLand(in: &ctx, size: size) }
                Canvas { ctx, size in drawOverlay(in: &ctx, size: size) }
                    .complicationForeground()
            }
        }
    }

    private func layout(_ size: CGSize) -> MapLayout {
        MapLayout(size: size, scale: displayScale, pitchPixels: dotPitchPixels)
    }

    /// Land dots, shaded by the sun's altitude at each dot's centre: day, twilight (down to 12°
    /// below the horizon) or night. ClockKit archives the drawing of all 144 timeline entries and
    /// hands it to the watch face, so it has to stay small: each run of neighbouring dots with the
    /// same shade in a row is one rectangle, filled with a tiled image of a single dot. That is
    /// at most about 220 rectangles instead of 1,431 dots, and draws the same pixels.
    private func drawLand(in ctx: inout GraphicsContext, size: CGSize) {
        let map = layout(size)
        let land = LandMask.grid(dotCols: map.dotCols, dotRows: map.dotRows)
        let sun = Solar(date: date)
        let top = LandMask.latTop, bottom = LandMask.latBottom

        var runs = [Path(), Path(), Path()]  // day, twilight, night
        for r in 0..<map.dotRows {
            let lat = top - (Double(r) + 0.5) * (top - bottom) / Double(map.dotRows)
            var start = 0, shade = -1  // the current run's first column and shade; -1 is sea
            for c in 0...map.dotCols {  // one past the end, to close the last run
                var s = -1
                if c < map.dotCols, land[r * map.dotCols + c] {
                    let lon = -180 + (Double(c) + 0.5) * 360 / Double(map.dotCols)
                    let alt = sun.altitude(lat: lat, lon: lon)
                    s = alt > 0 ? 0 : alt > -12 ? 1 : 2
                }
                guard s != shade else { continue }
                if shade >= 0 { runs[shade].addRect(map.cells(row: r, cols: start..<c)) }
                start = c
                shade = s
            }
        }
        for (path, alpha) in zip(runs, [dayAlpha, twilightAlpha, nightAlpha]) where !path.isEmpty {
            let tile = DotTile.image(pitchPixels: dotPitchPixels, dotPixels: dotPixels,
                                     alpha: alpha, scale: displayScale)
            // A tile can't fail to build in practice; solid runs beat land vanishing.
            ctx.fill(path, with: tile.map { .tiledImage($0, origin: map.origin) }
                                 ?? .color(.white.opacity(alpha)))
        }
    }

    /// Terminator curve and saved location: the parts tinted on a coloured face.
    private func drawOverlay(in ctx: inout GraphicsContext, size: CGSize) {
        let map = layout(size)
        let sun = Solar(date: date)

        var path = Path()
        let steps = 120
        for i in 0...steps {
            let lon = -180 + 360 * Double(i) / Double(steps)
            let p = map.point(lat: sun.terminatorLatitude(lon: lon), lon: lon)
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        ctx.stroke(path, with: .color(accent), lineWidth: 1.5)

        // About 2.5 dots wide: small enough to point at a region, the black ring keeps it
        // readable on top of land dots and the curve.
        if let m = marker {
            let p = map.point(lat: m.lat, lon: m.lon)
            let outer = CGRect(x: p.x - 2.25, y: p.y - 2.25, width: 4.5, height: 4.5)
            let inner = outer.insetBy(dx: 1, dy: 1)
            ctx.fill(Path(ellipseIn: outer), with: .color(.black))
            ctx.fill(Path(ellipseIn: inner), with: .color(accent))
        }
    }
}

/// "50.0874°N 14.4213°E" style text. Four decimals is about 11 m, matching a good GPS fix.
func formatCoordinates(lat: Double, lon: Double) -> String {
    let ns = lat >= 0 ? "N" : "S", ew = lon >= 0 ? "E" : "W"
    return String(format: "%.4f°%@ %.4f°%@", abs(lat), ns, abs(lon), ew)
}
