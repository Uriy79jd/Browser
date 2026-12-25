import CoreLocation
import Foundation

/// Where the sun is, so the sky in the app can match the one outside.
enum Sun {
    /// Height of the sun above the horizon in degrees, and whether it is climbing.
    static func height(at date: Date, latitude: Double, longitude: Double) -> (degrees: Double, rising: Bool) {
        func altitude(_ d: Date) -> Double {
            let rad = Double.pi / 180, n = d.timeIntervalSince1970 / 86400 + 2440587.5 - 2451545.0
            let g = (357.529 + 0.98560028 * n) * rad, q = 280.459 + 0.98564736 * n
            let l = (q + 1.915 * sin(g) + 0.020 * sin(2 * g)) * rad, e = (23.439 - 0.00000036 * n) * rad
            let ra = atan2(cos(e) * sin(l), cos(l)), dec = asin(sin(e) * sin(l))
            let sidereal = (18.697374558 + 24.06570982441908 * n) * 15 + longitude
            let hour = sidereal * rad - ra
            return asin(sin(latitude * rad) * sin(dec) + cos(latitude * rad) * cos(dec) * cos(hour)) / rad
        }
        let now = altitude(date)
        return (now, altitude(date.addingTimeInterval(300)) > now)
    }

    static func world(at date: Date, place: CLLocationCoordinate2D?) -> String {
        if let p = place {
            let s = height(at: date, latitude: p.latitude, longitude: p.longitude)
            if s.degrees < -7 { return "night" }
            if s.degrees < 9 { return s.rising ? "dawn" : "dusk" }
            return "day"
        }
        switch Calendar.current.component(.hour, from: date) {      // no location: go by the clock
        case 6..<9: return "dawn"
        case 9..<17: return "day"
        case 17..<20: return "dusk"
        default: return "night"
        }
    }
}

/// A rough idea of where the phone is. Only asked for by the Automatic sky, and never sent anywhere.
@MainActor @Observable
final class Place: NSObject, CLLocationManagerDelegate {
    static let shared = Place()
    private(set) var here: CLLocationCoordinate2D?
    private(set) var refused = false
    @ObservationIgnored private let manager = CLLocationManager()

    override private init() {
        super.init()
        let d = UserDefaults.standard
        if d.object(forKey: "lat") != nil { here = CLLocationCoordinate2D(latitude: d.double(forKey: "lat"), longitude: d.double(forKey: "lon")) }
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced
    }
    func ask() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: refused = false; manager.requestLocation()
        default: refused = true
        }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        Task { @MainActor in if Style.shared.mode == .day { if manager.authorizationStatus != .notDetermined { ask() } } }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        guard let c = l.last?.coordinate else { return }
        Task { @MainActor in
            here = c
            // Rounded to about ten kilometres: enough for a sunset.
            UserDefaults.standard.set((c.latitude * 10).rounded() / 10, forKey: "lat"); UserDefaults.standard.set((c.longitude * 10).rounded() / 10, forKey: "lon")
            Style.shared.refresh()
        }
    }
    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {}
}
