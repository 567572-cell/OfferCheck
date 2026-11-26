import Foundation
import CoreLocation

/// Tracks shift time and distance. Location running in the background also keeps
/// the app awake so it can receive offers while you're in the driver app.
final class ShiftTracker: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var isOnShift = false
    @Published private(set) var startedAt: Date?
    @Published private(set) var metres: Double = 0
    @Published private(set) var now = Date()

    private let manager = CLLocationManager()
    private var lastLocation: CLLocation?
    private var ticker: Timer?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 15
        manager.activityType = .automotiveNavigation
        manager.pausesLocationUpdatesAutomatically = false
    }

    var miles: Double { metres / 1609.344 }
    var elapsed: TimeInterval { startedAt.map { now.timeIntervalSince($0) } ?? 0 }

    func start() {
        manager.requestAlwaysAuthorization()
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        metres = 0
        lastLocation = nil
        startedAt = Date()
        isOnShift = true
        manager.startUpdatingLocation()
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.now = Date() }
    }

    func stop() {
        manager.stopUpdatingLocation()
        ticker?.invalidate()
        isOnShift = false
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        for loc in locations where loc.horizontalAccuracy > 0 && loc.horizontalAccuracy < 50 {
            if let last = lastLocation {
                let d = loc.distance(from: last)
                if d < 1000 { metres += d }   // ignore GPS jumps
            }
            lastLocation = loc
        }
    }
}
