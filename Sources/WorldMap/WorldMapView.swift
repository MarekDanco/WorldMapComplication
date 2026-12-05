import SwiftUI

/// Dotted world map with live day/night shading, the terminator curve
/// and a marker for the saved location. Draws at any size.
struct WorldMapView: View {
    let date: Date
    var marker: (lat: Double, lon: Double)?
    var caption: String? = nil

    // Colours close to Apple's World Clock complication.
    var dayDot = Color.white.opacity(0.85)
    var twilightDot = Color.white.opacity(0.45)
    var nightDot = Color.white.opacity(0.18)
    var curve = Color.orange

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let caption {
                Text(caption)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(curve)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Canvas { ctx, size in
                draw(in: &ctx, size: size)
            }
        }
    }

    private func draw(in ctx: inout GraphicsContext, size: CGSize) {
        let sun = Solar(date: date)
        let cols = LandMask.cols, rows = LandMask.rows
        let latTop = LandMask.latTop, latBottom = LandMask.latBottom
        let cellW = size.width / CGFloat(cols)
        let cellH = size.height / CGFloat(rows)
        let dot = min(cellW, cellH) * 0.62

        func x(_ lon: Double) -> CGFloat { CGFloat((lon + 180) / 360) * size.width }
        func y(_ lat: Double) -> CGFloat { CGFloat((latTop - lat) / (latTop - latBottom)) * size.height }

        // Land dots, shaded by sun altitude at the cell centre.
        for r in 0..<rows {
            let lat = latTop - (Double(r) + 0.5) * (latTop - latBottom) / Double(rows)
            for c in 0..<cols where LandMask.grid[r][c] {
                let lon = -180 + (Double(c) + 0.5) * 360 / Double(cols)
                let alt = sun.altitude(lat: lat, lon: lon)
                let colour = alt > 0 ? dayDot : (alt > -12 ? twilightDot : nightDot)
                let cx = (CGFloat(c) + 0.5) * cellW, cy = (CGFloat(r) + 0.5) * cellH
                let rect = CGRect(x: cx - dot / 2, y: cy - dot / 2, width: dot, height: dot)
                ctx.fill(Path(rect), with: .color(colour))
            }
        }

        // Terminator curve.
        var path = Path()
        let steps = 120
        for i in 0...steps {
            let lon = -180 + 360 * Double(i) / Double(steps)
            let lat = min(latTop, max(latBottom, sun.terminatorLatitude(lon: lon)))
            let p = CGPoint(x: x(lon), y: y(lat))
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        ctx.stroke(path, with: .color(curve), lineWidth: 1.5)

        // Saved location.
        if let m = marker {
            let p = CGPoint(x: x(m.lon), y: y(min(latTop, max(latBottom, m.lat))))
            let outer = CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7)
            let inner = outer.insetBy(dx: 1.5, dy: 1.5)
            ctx.fill(Path(ellipseIn: outer), with: .color(.black))
            ctx.fill(Path(ellipseIn: inner), with: .color(curve))
        }
    }
}

/// "50.10°N 14.40°E" style text.
func formatCoordinates(lat: Double, lon: Double) -> String {
    let ns = lat >= 0 ? "N" : "S", ew = lon >= 0 ? "E" : "W"
    return String(format: "%.2f°%@ %.2f°%@", abs(lat), ns, abs(lon), ew)
}
