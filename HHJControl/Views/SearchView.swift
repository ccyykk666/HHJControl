import MapKit
import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var search = SearchService()
    @State private var showAllCities = false
    @State private var regionMode: SearchRegionMode = .domestic
    @State private var isScrolled = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if !trimmedQuery.isEmpty {
                        if !search.cities.isEmpty || !search.results.isEmpty {
                            if !search.cities.isEmpty {
                                sectionTitleRow("主要城市", topPadding: 0)
                                let visibleCities = Array(search.cities.prefix(showAllCities ? search.cities.count : 10))
                                let hasToggle = search.cities.count > 10
                                let totalRows = visibleCities.count + (hasToggle ? 1 : 0)

                                ForEach(Array(visibleCities.enumerated()), id: \.element.id) { index, city in
                                    groupedCardRow(index: index, total: totalRows) {
                                        placeButton(city)
                                    }
                                }
                                if hasToggle {
                                    groupedCardRow(index: visibleCities.count, total: totalRows) {
                                        Button {
                                            withAnimation(.snappy(duration: 0.2)) {
                                                showAllCities.toggle()
                                            }
                                        } label: {
                                            Text(showAllCities ? "收起城市" : "更多城市")
                                                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .foregroundStyle(.tint)
                                    }
                                }
                            }

                            if !search.results.isEmpty {
                                if !search.cities.isEmpty {
                                    sectionTitleRow("其他搜索结果", topPadding: 18)
                                }
                                ForEach(Array(search.results.enumerated()), id: \.element.id) { index, place in
                                    groupedCardRow(index: index, total: search.results.count) {
                                        placeButton(place)
                                    }
                                }
                            }
                        } else if !search.completions.isEmpty {
                            if search.isSearching {
                                HStack(spacing: 8) {
                                    ProgressView()
                                    Text("正在获取位置…")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 24)
                                .padding(.bottom, 8)
                                .listRowInsets(EdgeInsets())
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                            } else if let error = search.errorMessage {
                                Text(error)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 24)
                                    .padding(.bottom, 8)
                                    .listRowInsets(EdgeInsets())
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(Color.clear)
                            }

                            ForEach(Array(search.completions.enumerated()), id: \.element) { index, result in
                                groupedCardRow(index: index, total: search.completions.count) {
                                    PlaceListButton(title: result.title, subtitle: result.subtitle) {
                                        choose(result)
                                    }
                                }
                            }
                        }
                    }
                } header: {
                    Picker("搜索区域", selection: $regionMode) {
                        ForEach(SearchRegionMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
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
            .scrollDismissesKeyboard(.interactively)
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
            .overlay { emptyStateOverlay }
            .navigationTitle("搜索")
            .searchable(text: $search.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "地址或地点")
            .onSubmit(of: .search) { search.submit() }
            .onAppear { configureSearch() }
            .onChange(of: search.query) { showAllCities = false }
            .onChange(of: regionMode) { _, _ in configureSearch() }
            .onDisappear { search.stop() }
        }
    }

    private var trimmedQuery: String {
        search.query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @ViewBuilder
    private var emptyStateOverlay: some View {
        if trimmedQuery.isEmpty {
            ContentUnavailableView("搜索地点", systemImage: "magnifyingglass", description: Text("输入地址、地标或商户名称。"))
                .allowsHitTesting(false)
        } else if search.cities.isEmpty && search.results.isEmpty && search.completions.isEmpty {
            if let error = search.errorMessage {
                ContentUnavailableView("搜索失败", systemImage: "exclamationmark.magnifyingglass", description: Text(error))
                    .allowsHitTesting(false)
            } else if search.isSearching {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("正在搜索…")
                        .foregroundStyle(.secondary)
                }
                .allowsHitTesting(false)
            } else {
                ContentUnavailableView("暂无结果", systemImage: "magnifyingglass")
                    .allowsHitTesting(false)
            }
        }
    }

    private func sectionTitleRow(_ title: String, topPadding: CGFloat) -> some View {
        Text(title)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 36)
            .padding(.top, topPadding)
            .padding(.bottom, 8)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }

    private func groupedCardRow<Content: View>(
        index: Int,
        total: Int,
        @ViewBuilder content: () -> Content
    ) -> some View {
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
            content()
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
