import ClockKit
import SwiftUI

/// World map with live day/night shading, the terminator curve
/// and a marker for the saved location. Draws at any size.
struct WorldMapView: View {
    let date: Date
    var marker: (lat: Double, lon: Double)?
    var caption: String? = nil

    // Land is white at these opacities. They give off about as much light as the dotted map's
    // 0.85, 0.45 and 0.18, which lit only 4 pixels in 9; an OLED's power follows its light.
    var dayAlpha = 0.6
    var twilightAlpha = 0.3
    var nightAlpha = 0.11
    var curve = Color.orange

    /// Land cell spacing and dot size in device pixels (a Series 5 has 2 pixels per point).
    /// Equal values draw solid land at full resolution with smooth coastlines (since 2026-12-14);
    /// 3 and 2 give the earlier dotted map. Whole pixels keep every dot crisp and evenly spaced.
    var dotPitchPixels = 1
    var dotPixels = 1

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
            // the land stays grey and keeps showing day and night by brightness.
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

    /// Land in three brightnesses: day, twilight (down to 12° below the horizon) and night.
    /// Brightness is opacity only: a tinted face keeps just each pixel's opacity and paints it
    /// white or in the face colour, so anything drawn dark shows up bright (black shapes over the
    /// night side came out white on 2026-12-14). ClockKit also archives the drawing of all 144
    /// timeline entries for the face, so each must stay small: here it is three fills of one
    /// cached land image at any resolution. Night covers the whole map; twilight and day, on
    /// top, add to it where the sun is higher.
    private func drawLand(in ctx: inout GraphicsContext, size: CGSize) {
        let map = layout(size)
        guard let land = LandImage.image(dotCols: map.dotCols, dotRows: map.dotRows,
                                         pitchPixels: dotPitchPixels, dotPixels: dotPixels,
                                         scale: displayScale)
        else { return }
        // Tiled from the map's corner, the image lies exactly once over the map. A tiled-image
        // fill kept its size on the face (the dotted map's dot tile); a plain image draw seemed
        // to come out smaller there (2026-12-14).
        let shading = GraphicsContext.Shading.tiledImage(land, origin: map.origin)
        let sun = Solar(date: date)
        // White layers stack as 1 - (1 - a)(1 - b); these steps bring full land to each brightness.
        let twilightStep = (twilightAlpha - nightAlpha) / max(1 - nightAlpha, 0.01)
        let dayStep = (dayAlpha - twilightAlpha) / max(1 - twilightAlpha, 0.01)
        let evenOdd = FillStyle(eoFill: true)

        ctx.opacity = nightAlpha
        ctx.fill(Path(map.rect), with: shading)
        ctx.opacity = max(twilightStep, 0)
        ctx.fill(map.litSide(of: sun, above: -12), with: shading, style: evenOdd)
        ctx.opacity = max(dayStep, 0)
        ctx.fill(map.litSide(of: sun, above: 0), with: shading, style: evenOdd)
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
