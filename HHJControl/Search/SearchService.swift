import MapKit
import SwiftUI

struct SearchResolvedPlace: Identifiable {
    let id: String
    let mapItem: MKMapItem?
    let coordinate: CLLocationCoordinate2D
    let title: String
    let subtitle: String
    let administrativeArea: String?
}

enum SearchRegionMode: String, CaseIterable, Identifiable {
    case domestic = "国内"
    case international = "国外"

    var id: Self { self }
}

@MainActor
final class SearchService: NSObject, ObservableObject, @preconcurrency MKLocalSearchCompleterDelegate {
    @Published var query = "" {
        didSet {
            guard query != oldValue else { return }
            refresh()
        }
    }
    @Published private(set) var completions: [MKLocalSearchCompletion] = []
    @Published private(set) var cities: [SearchResolvedPlace] = []
    @Published private(set) var results: [SearchResolvedPlace] = []
    @Published private(set) var errorMessage: String?
    @Published private(set) var isSearching = false
    private let completer = MKLocalSearchCompleter()
    private var region = MKCoordinateRegion(
        center: .init(latitude: 23.1291, longitude: 113.2644),
        latitudinalMeters: 50_000,
        longitudinalMeters: 50_000
    )
    private var regionPriority: MKLocalSearchRegionPriority = .default
    private var mode: SearchRegionMode = .domestic
    private var isVisible = false
    private var activeSearch: MKLocalSearch?
    private var searchTask: Task<Void, Never>?
    private let geoapify = GeoapifyService()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    func configure(region mapRegion: MKCoordinateRegion, mode: SearchRegionMode) {
        self.mode = mode
        isVisible = true
        switch mode {
        case .domestic:
            region = MKCoordinateRegion(
                center: .init(latitude: 30, longitude: 105),
                span: .init(latitudeDelta: 58, longitudeDelta: 68)
            )
            regionPriority = .required
        case .international:
            region = mapRegion
            regionPriority = .default
        }

        completer.region = region
        completer.regionPriority = regionPriority
        refresh()
    }

    func stop() {
        isVisible = false
        cancelPending()
    }

    private func cancelPending() {
        searchTask?.cancel()
        searchTask = nil
        activeSearch?.cancel()
        activeSearch = nil
        completer.cancel()
        completer.queryFragment = ""
        isSearching = false
    }

    private func refresh() {
        cancelPending()
        results = []
        completions = []
        errorMessage = nil
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        cities = isVisible && mode == .international && !text.isEmpty ? CountryCities.matches(text) : []
        guard isVisible, !text.isEmpty else { return }
        isSearching = true
        if mode == .domestic {
            completer.queryFragment = text
        } else {
            scheduleSearch()
        }
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        guard !completer.queryFragment.isEmpty else { return }
        isSearching = false
        errorMessage = nil
        completions = completer.results
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        guard !completer.queryFragment.isEmpty else { return }
        isSearching = false
        errorMessage = error.localizedDescription
    }

    func submit() {
        guard isVisible else { return }
        cancelPending()
        completions = []
        results = []
        if mode == .domestic { performDomesticSearch() }
        else { performInternationalSearch() }
    }

    private func scheduleSearch() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        searchTask?.cancel()
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, let self else { return }
            await self.performInternationalSearch(text: text, submitted: false)
        }
    }

    private func performDomesticSearch() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        activeSearch?.cancel()
        errorMessage = nil
        isSearching = true

        let request = MKLocalSearch.Request(naturalLanguageQuery: text, region: region)
        request.regionPriority = regionPriority
        request.resultTypes = [.address, .pointOfInterest]
        let search = MKLocalSearch(request: request)
        activeSearch = search
        search.start { [weak self] response, error in
            Task { @MainActor in
                guard let self, self.activeSearch === search else { return }
                self.activeSearch = nil
                self.isSearching = false
                if let error {
                    self.errorMessage = error.localizedDescription
                    return
                }
                self.results = response?.mapItems.map(self.resolvedPlace(from:)) ?? []
                if self.results.isEmpty { self.errorMessage = "未找到相关地点" }
            }
        }
    }

    private func performInternationalSearch() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        searchTask?.cancel()
        searchTask = Task { [weak self] in
            guard let self else { return }
            await self.performInternationalSearch(text: text, submitted: true)
        }
    }

    private func performInternationalSearch(text: String, submitted: Bool) async {
        errorMessage = nil
        isSearching = true
        do {
            let bias = CoordinateConverter.usesGCJ02(region.center) ? nil : region.center
            let places = try await geoapify.search(text, bias: bias, submitted: submitted)
            guard !Task.isCancelled, query.trimmingCharacters(in: .whitespacesAndNewlines) == text else { return }
            var seen = Set<String>()
            results = places.filter { seen.insert($0.id).inserted }.map {
                SearchResolvedPlace(
                    id: $0.id,
                    mapItem: nil,
                    coordinate: $0.coordinate,
                    title: $0.title,
                    subtitle: $0.subtitle,
                    administrativeArea: $0.administrativeArea
                )
            }
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }

        // Keep autocomplete cheap. A deliberate submit also searches Apple POIs.
        if submitted || results.isEmpty {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = text
            request.resultTypes = [.address, .pointOfInterest]
            if !CoordinateConverter.usesGCJ02(region.center) { request.region = region }
            let search = MKLocalSearch(request: request)
            activeSearch = search
            let response = try? await search.start()
            guard !Task.isCancelled, activeSearch === search else { return }
            activeSearch = nil
            for item in response?.mapItems ?? [] {
                let code = item.addressRepresentations?.region?.identifier ?? item.placemark.isoCountryCode
                let coordinate = item.location.coordinate
                guard CLLocationCoordinate2DIsValid(coordinate),
                      code?.uppercased() != "CN", !CoordinateConverter.usesGCJ02(coordinate) else { continue }
                let place = resolvedPlace(from: item)
                let duplicate = results.contains { existing in
                    let distance = item.location.distance(from: CLLocation(
                        latitude: existing.coordinate.latitude, longitude: existing.coordinate.longitude))
                    return distance < 5 || (distance < 80 && existing.title == place.title)
                }
                if !duplicate { results.append(place) }
            }
        }
        errorMessage = results.isEmpty ? (errorMessage ?? "未找到相关地点") : nil
        isSearching = false
    }

    func resolve(_ completion: MKLocalSearchCompletion, onSelect: @escaping @MainActor (SearchResolvedPlace) -> Void) {
        cancelPending()
        errorMessage = nil
        isSearching = true
        let request = MKLocalSearch.Request(completion: completion)
        request.region = region
        request.regionPriority = regionPriority
        let search = MKLocalSearch(request: request)
        activeSearch = search
        search.start { [weak self] response, error in
            Task { @MainActor in
                guard let self, self.activeSearch === search else { return }
                self.activeSearch = nil
                self.isSearching = false
                guard let item = response?.mapItems.first else {
                    self.errorMessage = error?.localizedDescription ?? "未找到该地点"
                    return
                }
                onSelect(SearchResolvedPlace(
                    id: UUID().uuidString,
                    mapItem: item,
                    coordinate: item.location.coordinate,
                    title: item.name.flatMap { $0.isEmpty ? nil : $0 } ?? completion.title,
                    subtitle: completion.subtitle,
                    administrativeArea: nil
                ))
            }
        }
    }

    private func resolvedPlace(from item: MKMapItem) -> SearchResolvedPlace {
        SearchResolvedPlace(
            id: UUID().uuidString,
            mapItem: item,
            coordinate: item.location.coordinate,
            title: item.name.flatMap { $0.isEmpty ? nil : $0 }
                ?? item.address?.shortAddress
                ?? "已选择的位置",
            subtitle: item.address?.fullAddress ?? "",
            administrativeArea: nil
        )
    }
}
