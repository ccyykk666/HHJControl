import CoreLocation
import Foundation

/// An independent Core Location observation, never a BLE acknowledgement.
@MainActor
final class LocationVerifier: NSObject, @preconcurrency CLLocationManagerDelegate {
    enum Result: Equatable {
        case matched(Int)
        case timedOut(Int?)
        case unavailable
    }

    private let manager = CLLocationManager()
    private var target: CLLocation?
    private var submittedAt = Date.distantPast
    private var lastDistance: Int?
    private var completion: ((Result) -> Void)?
    private var timeout: Task<Void, Never>?

    func start(_ selection: LocationSelection, completion: @escaping (Result) -> Void) {
        cancel()
        guard manager.authorizationStatus != .denied, manager.authorizationStatus != .restricted,
              manager.authorizationStatus != .notDetermined else {
            completion(.unavailable)
            return
        }
        self.completion = completion
        target = CLLocation(latitude: selection.wgs84Latitude, longitude: selection.wgs84Longitude)
        submittedAt = Date()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.startUpdatingLocation()
        timeout = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled, let self else { return }
            self.finish(.timedOut(self.lastDistance))
        }
    }

    func cancel() {
        timeout?.cancel()
        timeout = nil
        manager.stopUpdatingLocation()
        target = nil
        lastDistance = nil
        completion = nil
    }

    private func finish(_ result: Result) {
        let callback = completion
        cancel()
        callback?(result)
    }

    static func distance(_ fix: CLLocation, to target: CLLocation, since start: Date, now: Date) -> Double? {
        let age = now.timeIntervalSince(fix.timestamp)
        guard fix.timestamp > start, (0...5).contains(age),
              (0...30).contains(fix.horizontalAccuracy), CLLocationCoordinate2DIsValid(fix.coordinate) else { return nil }
        return fix.distance(from: target)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let target else { return }
        for fix in locations.reversed() {
            guard let distance = Self.distance(fix, to: target, since: submittedAt, now: Date()) else { continue }
            let meters = Int(distance.rounded())
            lastDistance = meters
            if distance <= 30 { finish(.matched(meters)) }
            return
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if (error as? CLError)?.code != .locationUnknown { finish(.unavailable) }
    }
}
