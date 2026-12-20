import SwiftUI
import UIKit

struct LocationView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bluetooth: HHJBluetoothController
    let ready: Bool
    @State private var panelVisible = false
    @State private var nextTab: AppModel.Tab?
    @State private var detent = MapPanel.expanded
    @State private var showDevices = false
    @State private var showConnectionNotice = false
    @State private var connectionNoticeTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ZStack {
                HHJMapView(selection: $model.selection, mapRequestID: model.mapRequestID) { coordinate, source, reverseGeocodingDelay in
                    model.select(
                        coordinate,
                        source: source,
                        moveMap: false,
                        reverseGeocodingDelay: reverseGeocodingDelay
                    )
                } onRegionChange: { region in
                    model.updateSearchRegion(region)
                } onUserLocationUpdate: { location in
                    model.observeMapUserLocation(location)
                }
                .ignoresSafeArea()

                MapTopBlurView()
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                VStack {
                    if showConnectionNotice {
                        Label("设备已连接", systemImage: "checkmark.circle.fill")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .glassEffect(.regular, in: .capsule)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    Spacer()
                }
                .padding(.top, 8)
                .allowsHitTesting(false)

                Image(systemName: "plus")
                    .font(.title2.weight(.medium))
                    .foregroundStyle(.primary)
                    .allowsHitTesting(false)

                VStack(spacing: 12) {
                    Spacer()

                    HStack {
                        Spacer()
                        VStack(spacing: 0) {
                            Button { showDevices = true } label: {
                                Image(systemName: "antenna.radiowaves.left.and.right")
                                    .frame(width: 24, height: 24)
                                    .foregroundStyle(bluetooth.canSendLocation ? .green : .primary)
                            }
                            .padding(12)
                            .contentShape(Rectangle())
                            .buttonStyle(.plain)

                            Divider().padding(.horizontal, 10)

                            Button {
                                model.useCurrentLocation()
                            } label: {
                                Image(systemName: "location.fill").frame(width: 24, height: 24)
                            }
                            .padding(12)
                            .contentShape(Rectangle())
                            .buttonStyle(.plain)
                        }
                        .fixedSize()
                        .glassEffect(.regular, in: .capsule)
                    }
                }
                .safeAreaPadding(.horizontal)
                .padding(.bottom, (detent == MapPanel.collapsed ? MapPanel.smallHeight : MapPanel.fullHeight) + 12)
                .animation(.snappy, value: detent)
            }
            .toolbar(.hidden, for: .navigationBar)
            .onAppear { presentPanelIfReady() }
            .onChange(of: ready) { _, _ in presentPanelIfReady() }
            .sheet(isPresented: $panelVisible, onDismiss: {
                if let target = nextTab {
                    nextTab = nil
                    model.selectedTab = target
                }
            }) {
                MapPanel(detent: $detent) { target in
                    nextTab = target
                    panelVisible = false
                }
                    .presentationDetents([MapPanel.collapsed, MapPanel.expanded], selection: $detent)
                    .presentationDragIndicator(.visible)
                    .presentationBackgroundInteraction(.enabled)
                    .presentationCompactAdaptation(.none)
                    .interactiveDismissDisabled()
                    .sheet(isPresented: $showDevices) { DeviceView() }
                    .alert("提示", isPresented: Binding(
                        get: { model.notice != nil },
                        set: { if !$0 { model.notice = nil } }
                    )) {
                        Button("好", role: .cancel) { model.notice = nil }
                    } message: { Text(model.notice ?? "") }
            }
            .onChange(of: bluetooth.state) { _, state in
                guard state == .ready, !showDevices else { return }
                showConnectedNotice()
            }
            .onDisappear {
                connectionNoticeTask?.cancel()
            }
        }
    }

    private func presentPanelIfReady() {
        guard ready, model.selectedTab == .location, nextTab == nil, !panelVisible else { return }
        detent = MapPanel.expanded
        panelVisible = true
    }

    private func showConnectedNotice() {
        connectionNoticeTask?.cancel()
        withAnimation(.easeOut(duration: 0.2)) {
            showConnectionNotice = true
        }
        connectionNoticeTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1_500))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.2)) {
                showConnectionNotice = false
            }
        }
    }
}

private struct MapPanel: View {
    static let smallHeight: CGFloat = 82
    static let fullHeight: CGFloat = 248
    static let collapsed = PresentationDetent.height(smallHeight)
    static let expanded = PresentationDetent.height(fullHeight)

    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bluetooth: HHJBluetoothController
    @EnvironmentObject private var store: AppDataStore
    @Binding var detent: PresentationDetent
    let switchTab: (AppModel.Tab) -> Void
    @State private var favoriteAnimationTrigger = 0

    var body: some View {
        GeometryReader { proxy in
            let space = max(0, proxy.size.height - Self.smallHeight)
            VStack(spacing: 0) {
                details
                    .padding(.horizontal, 20)
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(height: space, alignment: .bottom)
                    .opacity(min(1, space / 120))
                    .clipped()
                    .allowsHitTesting(detent == Self.expanded)
                    .accessibilityHidden(detent == Self.collapsed)
                HStack(spacing: 0) {
                    tab(.location, "定位", "location.fill")
                    tab(.favorites, "收藏", "star.fill")
                    tab(.advanced, "高级", "slider.horizontal.3")
                    tab(.search, "搜索", "magnifyingglass")
                }
                .padding(.horizontal, 10)
                .padding(.top, 12)
                .frame(height: Self.smallHeight)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
        }
    }

    private func tab(_ tab: AppModel.Tab, _ title: String, _ symbol: String) -> some View {
        let selected = tab == model.selectedTab
        return Button {
            if selected {
                withAnimation { detent = Self.expanded }
            } else {
                switchTab(tab)
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 21, weight: .medium))
                Text(title).font(.caption2.weight(.medium))
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(selected ? Color.accentColor : Color.primary)
            .background(selected ? Color.primary.opacity(0.08) : Color.clear, in: Capsule())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.selection.address).font(.headline).lineLimit(2)
                    Text(model.administrativeArea)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer()
                Button {
                    store.toggleFavorite(model.selection)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    favoriteAnimationTrigger += 1
                } label: {
                    Image(systemName: store.isFavorite(model.selection) ? "star.fill" : "star")
                        .font(.title3)
                        .symbolEffect(.bounce, value: favoriteAnimationTrigger)
                        .foregroundStyle(store.isFavorite(model.selection) ? .orange : .primary)
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .buttonStyle(.plain)
            }
            Button {
                if model.sendSelection() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            } label: {
                Label("设置定位", systemImage: "location.circle.fill")
                    .frame(maxWidth: .infinity)
                    .font(.headline)
            }
            .buttonStyle(.glassProminent).controlSize(.large)
            .disabled(!bluetooth.canSendLocation || !model.selection.isValid)
        }
    }
}

private struct MapTopBlurView: UIViewRepresentable {
    func makeUIView(context: Context) -> TopBlurContainerView {
        TopBlurContainerView()
    }

    func updateUIView(_ uiView: TopBlurContainerView, context: Context) {
        uiView.setNeedsLayout()
    }
}

private final class TopBlurContainerView: UIView {
    private let backdrop = MotusMapBlurLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        if let backdrop { layer.addSublayer(backdrop) }
    }

    required init?(coder: NSCoder) { nil }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let backdrop else { return }
        let top = window?.safeAreaInsets.top ?? safeAreaInsets.top
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backdrop.isHidden = top <= 0
        backdrop.contentsScale = traitCollection.displayScale
        backdrop.frame = CGRect(x: 0, y: 0, width: bounds.width, height: top)
        CATransaction.commit()
    }
}
