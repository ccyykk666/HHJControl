import CoreLocation
import SwiftUI

struct FavoritesView: View {
    enum Segment: String, CaseIterable, Identifiable { case favorites = "收藏", recent = "最近"; var id: Self { self } }
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var store: AppDataStore
    @State private var segment: Segment = .favorites
    @State private var editingPlace: SavedPlace?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("内容", selection: $segment) { ForEach(Segment.allCases) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).padding()
                if segment == .favorites { favoritesList } else { recordsList }
            }
            .navigationTitle("地点")
            .sheet(item: $editingPlace) { place in FavoriteEditor(place: place) }
        }
    }

    private var favoritesList: some View {
        Group {
            if store.favorites.isEmpty { ContentUnavailableView("暂无收藏", systemImage: "star") }
            else {
                List {
                    ForEach(store.favorites) { place in
                        PlaceListButton(
                            title: place.name,
                            subtitle: coordinates(place.selection),
                            distanceText: distance(to: place.selection),
                            showsChevron: true
                        ) {
                            model.load(place.selection)
                        }
                        .swipeActions(edge: .leading) {
                            Button("编辑") { editingPlace = place }.tint(.blue)
                        }
                    }.onDelete(perform: store.removeFavorite)
                }
            }
        }
    }

    private var recordsList: some View {
        Group {
            if store.records.isEmpty { ContentUnavailableView("暂无记录", systemImage: "clock") }
            else {
                List {
                    ForEach(store.records) { record in
                        PlaceListButton(
                            title: record.selection.address,
                            subtitle: coordinates(record.selection),
                            distanceText: distance(to: record.selection),
                            showsChevron: true
                        ) {
                            model.load(record.selection)
                        }
                    }.onDelete(perform: store.removeRecord)
                }
            }
        }
    }

    private func coordinates(_ selection: LocationSelection) -> String {
        let latitude = CoordinateLabel.latitude(selection.wgs84Latitude)
        let longitude = CoordinateLabel.longitude(selection.wgs84Longitude)
        return "\(latitude)  \(longitude)\n" + String(format: "海拔 %.1f 米", selection.altitude)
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
