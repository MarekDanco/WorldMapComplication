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

    /// Stop listening once a fix is this good (metres). Open-sky GPS on the watch gets 5–15 m.
    private let goodEnough: CLLocationAccuracy = 30
    /// Give up waiting after this long and keep the best fix seen. In airplane mode the
    /// watch has GPS only (no Wi-Fi or phone help), and a cold start can take a minute.
    private let maxWait: TimeInterval = 60
    private var best: CLLocation?
    private var deadline: DispatchWorkItem?

    override init() {
        // Defaults to Prague until the first fix.
        hasFix = defaults.object(forKey: "lat") != nil
        latitude = defaults.object(forKey: "lat") as? Double ?? 50.09
        longitude = defaults.object(forKey: "lon") as? Double ?? 14.42
        showCoordinates = defaults.bool(forKey: "showCoordinates")
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func requestFix() {
        guard deadline == nil else { return }  // already listening
        status = "Locating…"
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .denied, .restricted: status = "Location access denied"
        default: startListening()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            if status == "Locating…" { startListening() }
        case .denied, .restricted:
            status = "Location access denied"
        default: break
        }
    }

    private func startListening() {
        best = nil
        let work = DispatchWorkItem { [weak self] in self?.finish() }
        deadline = work
        DispatchQueue.main.asyncAfter(deadline: .now() + maxWait, execute: work)
        manager.startUpdatingLocation()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        DispatchQueue.main.async {
            guard self.deadline != nil else { return }
            // Skip invalid fixes and stale cached ones from before this request.
            for loc in locations where loc.horizontalAccuracy >= 0 && loc.timestamp.timeIntervalSinceNow > -30 {
                if loc.horizontalAccuracy < self.best?.horizontalAccuracy ?? .infinity { self.best = loc }
            }
            guard let best = self.best else { return }
            // Every assignment redraws the screen, so only set it when the text changes.
            let text = "Locating… ±\(Int(best.horizontalAccuracy.rounded())) m"
            if self.status != text { self.status = text }
            // With Precise Location off, fixes stay kilometres wide, so waiting is pointless.
            if best.horizontalAccuracy <= self.goodEnough || manager.accuracyAuthorization == .reducedAccuracy {
                self.finish()
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // locationUnknown just means "no fix yet"; GPS keeps trying until the deadline.
        if (error as? CLError)?.code == .locationUnknown { return }
        DispatchQueue.main.async {
            self.best = nil
            self.finish()
            self.status = "No fix: \(error.localizedDescription)"
        }
    }

    private func finish() {
        deadline?.cancel()
        deadline = nil
        manager.stopUpdatingLocation()
        guard let loc = best else {
            status = "No fix within \(Int(maxWait)) s. Try outdoors."
            return
        }
        best = nil
        latitude = loc.coordinate.latitude
        longitude = loc.coordinate.longitude
        hasFix = true
        defaults.set(latitude, forKey: "lat")
        defaults.set(longitude, forKey: "lon")
        status = manager.accuracyAuthorization == .reducedAccuracy
            ? "Approximate (±\(Int(loc.horizontalAccuracy / 1000)) km): Precise Location is off for World Map"
            : "Updated, ±\(Int(loc.horizontalAccuracy.rounded())) m"
        ComplicationReloader.reload()
    }
}
