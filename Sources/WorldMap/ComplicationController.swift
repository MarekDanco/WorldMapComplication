import ClockKit
import SwiftUI

// ClockKit is deprecated in favour of WidgetKit, but WidgetKit needs an app
// extension, which the xtool watchOS fork can't build yet. ClockKit lives in
// the app itself and still works on watchOS 10 (the last release for Series 5).

/// The Objective-C name must match CLKComplicationPrincipalClass in Info.plist.
@objc(ComplicationController)
final class ComplicationController: NSObject, CLKComplicationDataSource {

    /// One entry every 10 minutes; the terminator moves 2.5° in that time,
    /// half a map dot, so the map never looks stale.
    private let step: TimeInterval = 10 * 60
    private let horizon: TimeInterval = 24 * 3600

    func getComplicationDescriptors(handler: @escaping ([CLKComplicationDescriptor]) -> Void) {
        handler([CLKComplicationDescriptor(identifier: "worldmap",
                                           displayName: "World Map",
                                           supportedFamilies: [.graphicRectangular])])
    }

    func getTimelineEndDate(for complication: CLKComplication,
                            withHandler handler: @escaping (Date?) -> Void) {
        handler(Date().addingTimeInterval(horizon))
    }

    func getPrivacyBehavior(for complication: CLKComplication,
                            withHandler handler: @escaping (CLKComplicationPrivacyBehavior) -> Void) {
        handler(.showOnLockScreen)
    }

    func getCurrentTimelineEntry(for complication: CLKComplication,
                                 withHandler handler: @escaping (CLKComplicationTimelineEntry?) -> Void) {
        handler(entry(at: Date(), for: complication))
    }

    func getTimelineEntries(for complication: CLKComplication, after date: Date, limit: Int,
                            withHandler handler: @escaping ([CLKComplicationTimelineEntry]?) -> Void) {
        // Align to the 10-minute grid so entries land on round times.
        let start = (date.timeIntervalSinceReferenceDate / step).rounded(.down) * step + step
        let count = min(limit, Int(horizon / step))
        handler((0..<count).compactMap { i in
            entry(at: Date(timeIntervalSinceReferenceDate: start + Double(i) * step), for: complication)
        })
    }

    func getLocalizableSampleTemplate(for complication: CLKComplication,
                                      withHandler handler: @escaping (CLKComplicationTemplate?) -> Void) {
        handler(template(date: Date()))
    }

    // MARK: -

    private func entry(at date: Date, for complication: CLKComplication) -> CLKComplicationTimelineEntry? {
        guard complication.family == .graphicRectangular, let t = template(date: date) else { return nil }
        return CLKComplicationTimelineEntry(date: date, complicationTemplate: t)
    }

    private func template(date: Date) -> CLKComplicationTemplate? {
        let defaults = UserDefaults.standard
        let lat = defaults.object(forKey: "lat") as? Double ?? 50.09
        let lon = defaults.object(forKey: "lon") as? Double ?? 14.42
        let caption = defaults.bool(forKey: "showCoordinates") ? formatCoordinates(lat: lat, lon: lon) : nil
        let view = WorldMapView(date: date, marker: (lat, lon), caption: caption)
        return CLKComplicationTemplateGraphicRectangularFullView(view)
    }
}

enum ComplicationReloader {
    static func reload() {
        let server = CLKComplicationServer.sharedInstance()
        server.activeComplications?.forEach { server.reloadTimeline(for: $0) }
    }
}
