import SwiftUI
import UIKit

struct LocationView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bluetooth: HHJBluetoothController
    @EnvironmentObject private var store: AppDataStore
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
                } onSettlingChange: { settling in
                    model.isSettlingMapSelection = settling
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
                        .disabled(!bluetooth.canSendLocation || !model.selection.isValid || model.isSettlingMapSelection)
                    }
                    .padding(18)
                    .glassEffect(
                        .regular,
                        in: ConcentricRectangle(
                            topLeadingCorner: .concentric(minimum: 28),
                            topTrailingCorner: .concentric(minimum: 28),
                            bottomLeadingCorner: .concentric(minimum: 28),
                            bottomTrailingCorner: .concentric(minimum: 28)
                        )
                    )
                }
                .safeAreaPadding(.horizontal).padding(.top, 8).padding(.bottom, 6)
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showDevices) { DeviceView() }
            .onChange(of: bluetooth.state) { _, state in
                guard state == .ready, !showDevices else { return }
                showConnectedNotice()
            }
            .onDisappear {
                connectionNoticeTask?.cancel()
            }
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
