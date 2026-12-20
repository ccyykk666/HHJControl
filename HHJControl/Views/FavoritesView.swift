import CoreLocation
import SwiftUI

struct FavoritesView: View {
    enum Segment: String, CaseIterable, Identifiable { case favorites = "收藏", recent = "最近"; var id: Self { self } }
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var store: AppDataStore
    @State private var segment: Segment = .favorites
    @State private var editingPlace: SavedPlace?
    @State private var isHeaderPinned = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    segmentPicker
                        .padding(.vertical, 2)
                        .opacity(isHeaderPinned ? 0 : 1)
                        .allowsHitTesting(!isHeaderPinned)
                        .onGeometryChange(for: Bool.self) { proxy in
                            proxy.frame(in: .scrollView).minY <= 4
                        } action: { _, pinned in
                            if isHeaderPinned != pinned {
                                isHeaderPinned = pinned
                            }
                        }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }

                if segment == .favorites {
                    if !store.favorites.isEmpty {
                        Section {
                            ForEach(store.favorites) { place in
                                placeRow(place.name, selection: place.selection)
                                    .swipeActions(edge: .leading) {
                                        Button("编辑") { editingPlace = place }.tint(.blue)
                                    }
                            }
                            .onDelete(perform: store.removeFavorite)
                        }
                    }
                } else {
                    if !store.records.isEmpty {
                        Section {
                            ForEach(store.records) { record in
                                placeRow(record.selection.address, selection: record.selection)
                            }
                            .onDelete(perform: store.removeRecord)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(14)
            .contentMargins(.top, 4, for: .scrollContent)
            .scrollEdgeEffectHidden(true, for: .top)
            .scrollEdgeEffectStyle(.soft, for: .bottom)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top <= 4
            } action: { _, atTop in
                if atTop && isHeaderPinned {
                    isHeaderPinned = false
                }
            }
            .overlay(alignment: .top) {
                if isHeaderPinned {
                    segmentPicker
                        .padding(.horizontal, 20)
                        .padding(.top, 4)
                        .padding(.bottom, 18)
                        .background(SoftHeaderBackdrop(active: true))
                }
            }
            .overlay {
                if segment == .favorites && store.favorites.isEmpty {
                    ContentUnavailableView("暂无收藏", systemImage: "star")
                        .allowsHitTesting(false)
                } else if segment == .recent && store.records.isEmpty {
                    ContentUnavailableView("暂无记录", systemImage: "clock")
                        .allowsHitTesting(false)
                }
            }
            .navigationTitle("地点")
            .sheet(item: $editingPlace) { place in FavoriteEditor(place: place) }
        }
    }

    private var segmentPicker: some View {
        Picker("内容", selection: $segment) {
            ForEach(Segment.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    private func placeRow(_ title: String, selection: LocationSelection) -> some View {
        let latitude = CoordinateLabel.latitude(selection.wgs84Latitude)
        let longitude = CoordinateLabel.longitude(selection.wgs84Longitude)
        return PlaceListButton(
            title: title,
            subtitle: latitude + "  " + longitude,
            distanceText: distance(to: selection),
            showsChevron: true
        ) {
            model.load(selection)
        }
    }

    private func distance(to selection: LocationSelection) -> String? {
        guard let origin = model.latestLocation else { return nil }
        let target = CLLocation(latitude: selection.wgs84Latitude, longitude: selection.wgs84Longitude)
        let meters = origin.distance(from: target)
        if meters < 999.5 { return String(format: "%.0f 米", meters) }
        return String(format: meters < 100_000 ? "%.1f 公里" : "%.0f 公里", meters / 1000)
    }
}

private struct FavoriteEditor: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: AppDataStore
    @State var place: SavedPlace
    @State private var altitude = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("名称", text: $place.name)
                TextField("海拔 -500...9000", text: $altitude).keyboardType(.numbersAndPunctuation)
            }
            .scrollEdgeEffectStyle(.soft, for: .all)
            .navigationTitle("编辑收藏")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        guard let value = Double(altitude), (-500...9000).contains(value), !place.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                        place.selection.altitude = value
                        store.updateFavorite(place); dismiss()
                    } label: { Image(systemName: "checkmark") }
                }
            }
            .onAppear { altitude = String(format: "%.1f", place.selection.altitude) }
        }
    }
}
