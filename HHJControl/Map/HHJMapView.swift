import MapKit
import SwiftUI

struct HHJMapView: UIViewRepresentable {
    @Binding var selection: LocationSelection
    var mapRequestID: UUID
    var onSelect: (CLLocationCoordinate2D, LocationSelection.Source, Duration) -> Void
    var onRegionChange: (MKCoordinateRegion) -> Void
    var onUserLocationUpdate: (CLLocation) -> Void
    var onSettlingChange: (Bool) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.delegate = context.coordinator
        map.showsCompass = true
        map.showsScale = true
        map.showsUserLocation = true
        map.pointOfInterestFilter = .includingAll
        let press = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.longPressed(_:)))
        press.minimumPressDuration = 0.45
        map.addGestureRecognizer(press)
        // Region callbacks also fire for tile/provider changes and recentering.
        for gesture in [UIPanGestureRecognizer(), UIPinchGestureRecognizer()] as [UIGestureRecognizer] {
            gesture.cancelsTouchesInView = false
            gesture.delegate = context.coordinator
            gesture.addTarget(context.coordinator, action: #selector(Coordinator.moved(_:)))
            map.addGestureRecognizer(gesture)
        }
        map.setRegion(.init(center: selection.mapCoordinate, latitudinalMeters: 1_000, longitudinalMeters: 1_000), animated: false)
        context.coordinator.lastRequestID = mapRequestID
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.lastRequestID != mapRequestID {
            context.coordinator.lastRequestID = mapRequestID
            context.coordinator.cancelSelection()
            if selection.source == .currentLocation {
                map.setRegion(.init(center: selection.mapCoordinate, latitudinalMeters: 1_000, longitudinalMeters: 1_000), animated: true)
            } else {
                map.setCenter(selection.mapCoordinate, animated: true)
            }
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
        var parent: HHJMapView
        var lastRequestID: UUID?
        private var userMoved = false
        var regionSelectionTask: Task<Void, Never>?
        init(parent: HHJMapView) { self.parent = parent }

        deinit {
            regionSelectionTask?.cancel()
        }

        func mapView(_ mapView: MKMapView, didUpdate userLocation: MKUserLocation) {
            guard let location = userLocation.location, location.horizontalAccuracy >= 0 else { return }
            parent.onUserLocationUpdate(location)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            true
        }

        private func setSettling(_ settling: Bool) {
            guard userMoved != settling else { return }
            userMoved = settling
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.parent.onSettlingChange(self.userMoved)
            }
        }

        func cancelSelection() {
            setSettling(false)
            regionSelectionTask?.cancel()
        }

        @objc func moved(_ gesture: UIGestureRecognizer) {
            if gesture.state == .began || gesture.state == .changed {
                regionSelectionTask?.cancel()
                setSettling(true)
            } else if gesture.state == .ended, let map = gesture.view as? MKMapView {
                scheduleSelection(map)
            }
        }

        func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {
            if userMoved { regionSelectionTask?.cancel() }
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            parent.onRegionChange(mapView.region)
            scheduleSelection(mapView)
        }

        private func scheduleSelection(_ map: MKMapView) {
            guard userMoved else { return }
            regionSelectionTask?.cancel()
            let coordinate = map.centerCoordinate
            regionSelectionTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(1_200))
                guard !Task.isCancelled, let self else { return }
                self.setSettling(false)
                self.parent.onSelect(coordinate, .map, .zero)
            }
        }

        @objc func longPressed(_ recognizer: UILongPressGestureRecognizer) {
            guard recognizer.state == .began, let map = recognizer.view as? MKMapView else { return }
            let coordinate = map.convert(recognizer.location(in: map), toCoordinateFrom: map)
            cancelSelection()
            map.setCenter(coordinate, animated: true)
            parent.onSelect(coordinate, .longPress, .milliseconds(800))
        }

    }
}
