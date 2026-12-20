import CoreLocation
import SwiftUI

struct FavoritesView: View {
    enum Segment: String, CaseIterable, Identifiable { case favorites = "收藏", recent = "最近"; var id: Self { self } }
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var store: AppDataStore
    @State private var segment: Segment = .favorites
    @State private var editingPlace: SavedPlace?
    @State private var isScrolled = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if segment == .favorites {
                        ForEach(Array(store.favorites.enumerated()), id: \.element.id) { index, place in
                            groupedRow(
                                place.name,
                                selection: place.selection,
                                index: index,
                                total: store.favorites.count
                            )
                            .swipeActions(edge: .leading) {
                                Button("编辑") { editingPlace = place }.tint(.blue)
                            }
                        }
                        .onDelete(perform: store.removeFavorite)
                    } else {
                        ForEach(Array(store.records.enumerated()), id: \.element.id) { index, record in
                            groupedRow(
                                record.selection.address,
                                selection: record.selection,
                                index: index,
                                total: store.records.count
                            )
                        }
                        .onDelete(perform: store.removeRecord)
                    }
                } header: {
                    Picker("内容", selection: $segment) {
                        ForEach(Segment.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .padding(.bottom, 16)
                    .background(
                        LinearGradient(
                            stops: [
                                .init(color: Color(uiColor: .systemGroupedBackground), location: 0),
                                .init(color: Color(uiColor: .systemGroupedBackground), location: 0.72),
                                .init(color: Color(uiColor: .systemGroupedBackground).opacity(0), location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .textCase(nil)
                    .listRowInsets(EdgeInsets())
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color(uiColor: .systemGroupedBackground))
            .scrollEdgeEffectStyle(.soft, for: .all)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 40
            } action: { _, scrolled in
                if isScrolled != scrolled {
                    withAnimation(.easeOut(duration: 0.14)) {
                        isScrolled = scrolled
                    }
                }
            }
            .overlay(alignment: .top) {
                Color(uiColor: .systemGroupedBackground)
                    .ignoresSafeArea(edges: .top)
                    .frame(height: 0)
                    .opacity(isScrolled ? 1 : 0)
                    .allowsHitTesting(false)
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

    private func groupedRow(_ title: String, selection: LocationSelection, index: Int, total: Int) -> some View {
        let isFirst = index == 0
        let isLast = index == total - 1
        let radius: CGFloat = 26
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: isFirst ? radius : 0,
            bottomLeadingRadius: isLast ? radius : 0,
            bottomTrailingRadius: isLast ? radius : 0,
            topTrailingRadius: isFirst ? radius : 0,
            style: .continuous
        )

        return VStack(spacing: 0) {
            placeRow(title, selection: selection)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            if !isLast {
                Divider()
                    .padding(.leading, 16)
            }
        }
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: shape)
        .padding(.horizontal, 20)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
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
