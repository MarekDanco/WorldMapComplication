import SwiftUI

@main
struct WorldMapApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @ObservedObject private var store = LocationStore.shared
    @AppStorage(RequestLog.key) private var requestLog = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                MapPreview(lat: store.latitude, lon: store.longitude)
                    .equatable()
                    .frame(height: 60)

                Text(formatCoordinates(lat: store.latitude, lon: store.longitude))
                    .font(.system(.footnote, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !store.hasFix {
                    Text("Default: Prague").font(.caption2).foregroundStyle(.secondary)
                }

                Button("Use current location") { store.requestFix() }
                if !store.status.isEmpty {
                    Text(store.status).font(.caption2).foregroundStyle(.secondary)
                }

                Toggle("Coordinates on face", isOn: $store.showCoordinates)
                    .font(.footnote)

                if !requestLog.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Complication requests").font(.caption2)
                        Text(requestLog)
                            .font(.system(size: 10, design: .monospaced))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 6)
                }
            }
            .padding(.horizontal, 4)
        }
    }
}

/// The map on the app screen. Equatable, so SwiftUI redraws it only when the location
/// changes (or each minute), not for every status message while the GPS is listening.
private struct MapPreview: View, Equatable {
    let lat: Double
    let lon: Double

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            WorldMapView(date: ctx.date, marker: (lat, lon))
        }
    }
}
