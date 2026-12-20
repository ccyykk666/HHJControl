import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage("didCompleteOnboarding") private var didCompleteOnboarding = false

    @State private var mapReady = false

    var body: some View {
        TabView(selection: $model.selectedTab) {
            Tab("定位", systemImage: "location.fill", value: AppModel.Tab.location) {
                LocationView(ready: mapReady)
                    .toolbar(.hidden, for: .tabBar)
            }
            Tab("收藏", systemImage: "star.fill", value: AppModel.Tab.favorites) { FavoritesView() }
            Tab("高级", systemImage: "slider.horizontal.3", value: AppModel.Tab.advanced) { AdvancedView() }
            Tab("搜索", systemImage: "magnifyingglass", value: AppModel.Tab.search) { SearchView() }
        }
        .sheet(
            isPresented: Binding(get: { !didCompleteOnboarding }, set: { if !$0 { didCompleteOnboarding = true } }),
            onDismiss: { startMap() }
        ) {
            OnboardingView { didCompleteOnboarding = true }
                .presentationSizing(.form.fitted(horizontal: false, vertical: true))
        }
        .onAppear {
            if didCompleteOnboarding { startMap() }
        }
    }

    private func startMap() {
        model.prepareForLaunch()
        mapReady = true
    }
}
