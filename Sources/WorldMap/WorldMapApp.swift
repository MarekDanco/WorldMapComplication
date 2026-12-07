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

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                TimelineView(.periodic(from: .now, by: 60)) { ctx in
                    WorldMapView(date: ctx.date, marker: (store.latitude, store.longitude))
                        .frame(height: 60)
                }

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
            }
            .padding(.horizontal, 4)
        }
    }
}
