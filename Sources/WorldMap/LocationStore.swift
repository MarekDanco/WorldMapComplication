import CoreLocation
import Foundation

/// Saved location and settings, shared by the app screen and the complication.
/// The location is only updated when you tap the button in the app, so the
/// complication itself never wakes the GPS. GPS works fine in airplane mode.
final class LocationStore: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = LocationStore()

    private let defaults = UserDefaults.standard
    private let manager = CLLocationManager()

    @Published var latitude: Double
    @Published var longitude: Double
    @Published var hasFix: Bool
    @Published var showCoordinates: Bool {
        didSet { defaults.set(showCoordinates, forKey: "showCoordinates"); ComplicationReloader.reload() }
    }
    @Published var status = ""

    override init() {
        // Defaults to Prague until the first fix.
        hasFix = defaults.object(forKey: "lat") != nil
        latitude = defaults.object(forKey: "lat") as? Double ?? 50.09
        longitude = defaults.object(forKey: "lon") as? Double ?? 14.42
        showCoordinates = defaults.bool(forKey: "showCoordinates")
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    func requestFix() {
        status = "Locating…"
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else {
            manager.requestLocation()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            if status == "Locating…" { manager.requestLocation() }
        case .denied, .restricted:
            status = "Location access denied"
        default: break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        DispatchQueue.main.async {
            self.latitude = loc.coordinate.latitude
            self.longitude = loc.coordinate.longitude
            self.hasFix = true
            self.defaults.set(self.latitude, forKey: "lat")
            self.defaults.set(self.longitude, forKey: "lon")
            self.status = "Updated"
            ComplicationReloader.reload()
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        DispatchQueue.main.async { self.status = "No fix: \(error.localizedDescription)" }
    }
}
