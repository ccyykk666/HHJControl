import MapKit
import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var search = SearchService()
    @State private var showAllCities = false
    @State private var regionMode: SearchRegionMode = .domestic

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("搜索区域", selection: $regionMode) {
                    ForEach(SearchRegionMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                Group {
                    if search.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        ContentUnavailableView("搜索地点", systemImage: "magnifyingglass", description: Text("输入地址、地标或商户名称。"))
                    } else if !search.cities.isEmpty || !search.results.isEmpty {
                        List {
                            if !search.cities.isEmpty {
                                Section("主要城市") {
                                    ForEach(search.cities.prefix(showAllCities ? search.cities.count : 10)) { city in
                                        placeButton(city)
                                    }
                                    if search.cities.count > 10 {
                                        Button(showAllCities ? "收起城市" : "更多城市") {
                                            showAllCities.toggle()
                                        }
                                    }
                                }
                            }
                            if !search.results.isEmpty {
                                Section {
                                    ForEach(search.results) { place in placeButton(place) }
                                } header: {
                                    if !search.cities.isEmpty { Text("其他搜索结果") }
                                }
                            }
                        }
                        .scrollEdgeEffectStyle(.soft, for: .all)
                    } else if search.completions.isEmpty {
                        if let error = search.errorMessage { ContentUnavailableView("搜索失败", systemImage: "exclamationmark.magnifyingglass", description: Text(error)) }
                        else if search.isSearching {
                            VStack(spacing: 12) {
                                ProgressView()
                                Text("正在搜索…")
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.top, 32)
                        }
                        else { ContentUnavailableView("暂无结果", systemImage: "magnifyingglass") }
                    } else {
                        if search.isSearching {
                            ProgressView("正在获取位置…")
                        } else if let error = search.errorMessage {
                            Text(error).font(.callout).foregroundStyle(.secondary)
                        }
                        List(search.completions, id: \.self) { result in
                            PlaceListButton(title: result.title, subtitle: result.subtitle) {
                                choose(result)
                            }
                        }
                        .scrollEdgeEffectStyle(.soft, for: .all)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .navigationTitle("搜索")
            .searchable(text: $search.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "地址或地点")
            .onSubmit(of: .search) { search.submit() }
            .onAppear { configureSearch() }
            .onChange(of: search.query) { showAllCities = false }
            .onChange(of: regionMode) { _, _ in configureSearch() }
            .onDisappear { search.stop() }
        }
    }

    private func placeButton(_ place: SearchResolvedPlace) -> some View {
        PlaceListButton(title: place.title, subtitle: place.subtitle) { choose(place) }
    }

    private func configureSearch() {
        search.configure(region: model.searchRegion, mode: regionMode)
    }

    private func choose(_ result: SearchResolvedPlace) {
        if let item = result.mapItem {
            model.select(item, title: result.title, regionFallback: result.subtitle)
        } else {
            model.selectResolvedSearch(
                coordinate: result.coordinate,
                title: result.title,
                administrativeArea: result.administrativeArea
            )
        }
        model.selectedTab = .location
    }

    private func choose(_ completion: MKLocalSearchCompletion) {
        search.resolve(completion) { place in
            guard model.selectedTab == .search else { return }
            choose(place)
        }
    }
}
