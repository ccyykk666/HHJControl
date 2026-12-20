import SwiftUI
import UIKit

struct LocationView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bluetooth: HHJBluetoothController
    @EnvironmentObject private var store: AppDataStore
    @State private var collapsed = false
    @State private var cardWidth: CGFloat = 0
    @State private var detailsHeight: CGFloat = 0
    @GestureState(resetTransaction: Transaction(animation: .snappy)) private var dragY: CGFloat = 0
    @State private var showDevices = false
    @State private var favoriteAnimationTrigger = 0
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

                    locationCard
                        .frame(maxWidth: .infinity)
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { cardWidth = $0 }
                }
                .safeAreaPadding(.horizontal).padding(.top, 8).padding(.bottom, 6)
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showDevices) { DeviceView() }
            .onChange(of: bluetooth.state) { _, state in
                guard state == .ready, !showDevices else { return }
                showConnectedNotice()
            }
            .onAppear { collapsed = false }
            .onDisappear {
                connectionNoticeTask?.cancel()
            }
        }
    }

    private var locationCard: some View {
        let height = max(detailsHeight, 1)
        let progress = min(1, max(0, (collapsed ? 0 : 1) - dragY / height))
        return VStack(spacing: 0) {
            Button {
                withAnimation(.snappy) { collapsed.toggle() }
            } label: {
                Capsule()
                    .fill(.secondary.opacity(0.55))
                    .frame(width: 38, height: 5)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44 - 18 * progress)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(collapsed ? "展开地点信息" : "收起地点信息")
            details
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
                .frame(width: cardWidth > 0 ? cardWidth : nil)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { detailsHeight = $0 }
                .frame(height: detailsHeight > 0 ? detailsHeight * progress : nil, alignment: .top)
                .opacity(progress)
                .clipped()
                .allowsHitTesting(!collapsed && dragY == 0)
                .accessibilityHidden(collapsed)
        }
        .frame(width: cardWidth > 0 ? min(cardWidth, 88 + max(0, cardWidth - 88) * progress) : nil)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .contentShape(Rectangle())
        .highPriorityGesture(
            DragGesture(minimumDistance: 10, coordinateSpace: .global)
                .updating($dragY) { value, offset, _ in
                    if abs(value.translation.height) > abs(value.translation.width) {
                        offset = value.translation.height
                    }
                }
                .onEnded { value in
                    guard abs(value.translation.height) > abs(value.translation.width) else { return }
                    let travel = value.predictedEndTranslation.height
                    guard abs(travel) > height * 0.35 else { return }
                    withAnimation(.snappy) { collapsed = travel > 0 }
                }
        )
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
