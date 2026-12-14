import Foundation

/// Where the sun is, from the NOAA low-precision solar position formulas.
/// Accurate to well under a degree, which is far finer than one map dot (5°).
struct Solar {
    /// Latitude of the subsolar point = solar declination, in degrees.
    let declination: Double
    /// Longitude of the subsolar point, in degrees east (-180...180).
    let subsolarLongitude: Double

    init(date: Date) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let c = cal.dateComponents([.year, .hour, .minute, .second], from: date)
        let dayOfYear = Double(cal.ordinality(of: .day, in: .year, for: date) ?? 1)
        let hours = Double(c.hour ?? 0) + Double(c.minute ?? 0) / 60 + Double(c.second ?? 0) / 3600
        let daysInYear = cal.range(of: .day, in: .year, for: date)?.count ?? 365

        // fractional year, radians
        let g = 2 * Double.pi / Double(daysInYear) * (dayOfYear - 1 + (hours - 12) / 24)

        // equation of time, minutes
        let eqTime = 229.18 * (0.000075 + 0.001868 * cos(g) - 0.032077 * sin(g)
                               - 0.014615 * cos(2 * g) - 0.040849 * sin(2 * g))
        // declination, radians
        let decl = 0.006918 - 0.399912 * cos(g) + 0.070257 * sin(g)
                 - 0.006758 * cos(2 * g) + 0.000907 * sin(2 * g)
                 - 0.002697 * cos(3 * g) + 0.00148 * sin(3 * g)

        declination = decl * 180 / .pi
        var lon = -15 * (hours - 12) - eqTime / 4
        lon = (lon + 540).truncatingRemainder(dividingBy: 360) - 180
        subsolarLongitude = lon
    }

    /// The stretch of meridian `lon` where the sun is lower than `altitude` degrees (at most 0),
    /// as a centre latitude and a half-width, in degrees. Along the meridian's whole great circle
    /// the sun's altitude falls toward one point, the farthest from the sun, and the stretch is
    /// centred there; latitudes past ±90 run on over the pole. A half-width of 0 means the sun is
    /// never that low on this meridian.
    func darkArc(lon: Double, below altitude: Double) -> (centre: Double, halfWidth: Double) {
        let r = Double.pi / 180
        // Along the great circle, sin(altitude) = a·sin(φ) + b·cos(φ) = R·sin(φ + atan2(b, a)),
        // lowest at φ = -90° - atan2(b, a), and below sin(altitude) within acos(q) of there.
        let a = sin(declination * r), b = cos(declination * r) * cos((lon - subsolarLongitude) * r)
        let amplitude = (a * a + b * b).squareRoot()
        guard amplitude > 1e-9 else { return (0, 0) }  // the sun is on the horizon all along it
        var centre = -90 - atan2(b, a) / r
        if centre <= -180 { centre += 360 }
        let q = -sin(altitude * r) / amplitude
        return (centre, q >= 1 ? 0 : acos(max(-1, q)) / r)
    }

    /// Latitude of the day/night line at a given longitude.
    func terminatorLatitude(lon: Double) -> Double {
        let r = Double.pi / 180
        // Near the equinoxes tan(decl) → 0 and the line turns vertical; nudge it.
        let d = abs(declination) < 0.05 ? (declination < 0 ? -0.05 : 0.05) : declination
        return atan(-cos((lon - subsolarLongitude) * r) / tan(d * r)) / r
    }
}
