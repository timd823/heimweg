import CoreLocation
import Observation

@MainActor @Observable
final class Standort: NSObject, CLLocationManagerDelegate {
    private(set) var ort: Punkt?
    private(set) var rechte: CLAuthorizationStatus = .notDetermined
    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var sitzung: CLBackgroundActivitySession?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        manager.distanceFilter = 25
        manager.activityType = .otherNavigation
        manager.pausesLocationUpdatesAutomatically = false
        rechte = manager.authorizationStatus
    }

    var erlaubt: Bool { rechte == .authorizedWhenInUse || rechte == .authorizedAlways }
    var abgelehnt: Bool { rechte == .denied || rechte == .restricted }

    func fragen() { manager.requestWhenInUseAuthorization() }

    func an() { if erlaubt { manager.startUpdatingLocation() } }
    func aus() { if sitzung == nil { manager.stopUpdatingLocation() } }

    /// Während eines Heimwegs bleibt die App auch im Hintergrund wach. iOS zeigt das mit dem blauen Pfeil an.
    func begleiten(_ ein: Bool) {
        guard ein != (sitzung != nil) else { return }
        manager.allowsBackgroundLocationUpdates = ein && erlaubt
        manager.desiredAccuracy = ein ? kCLLocationAccuracyHundredMeters : kCLLocationAccuracyNearestTenMeters
        if ein, erlaubt {
            sitzung = CLBackgroundActivitySession()
            manager.startUpdatingLocation()
        } else {
            sitzung?.invalidate()
            sitzung = nil
        }
    }

    func vorgeben(_ p: Punkt) { ort = p }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations orte: [CLLocation]) {
        guard let l = orte.last, l.horizontalAccuracy >= 0 else { return }
        let p = Punkt(lat: l.coordinate.latitude, lon: l.coordinate.longitude)
        Task { @MainActor in if Demo.szene == nil { self.ort = p } }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let neu = manager.authorizationStatus
        Task { @MainActor in
            self.rechte = neu
            self.an()
        }
    }
}
