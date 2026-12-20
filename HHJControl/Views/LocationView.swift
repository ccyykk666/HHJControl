import SwiftUI
import UIKit

struct LocationView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bluetooth: HHJBluetoothController
    @EnvironmentObject private var store: AppDataStore
    private enum SendFeedback: Equatable {
        case idle, sending, sent
    }

    @State private var showDevices = false
    @State private var favoriteAnimationTrigger = 0
    @State private var showConnectionNotice = false
    @State private var connectionNoticeTask: Task<Void, Never>?
    @State private var sendFeedback: SendFeedback = .idle
    @State private var sendFeedbackTask: Task<Void, Never>?
    @State private var sendBaselineConfirmation = 0
    @State private var sendStartedAt: Date?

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
                                Text(model.selection.address)
                                    .font(.headline)
                                    .lineLimit(2)
                                    .contentTransition(.opacity)
                                    .opacity(model.isSettlingMapSelection ? 0.55 : 1)
                                Group {
                                    if model.isSettlingMapSelection {
                                        HStack(spacing: 5) {
                                            ProgressView()
                                                .controlSize(.mini)
                                            Text("正在定位选点…")
                                        }
                                    } else {
                                        Text(model.administrativeArea)
                                    }
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .contentTransition(.opacity)
                            }
                            .animation(.easeInOut(duration: 0.22), value: model.selection.address)
                            .animation(.easeInOut(duration: 0.22), value: model.administrativeArea)
                            .animation(.easeInOut(duration: 0.18), value: model.isSettlingMapSelection)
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
                            triggerSendLocation()
                        } label: {
                            ZStack {
                                Label("设置定位", systemImage: "location.circle.fill")
                                    .opacity(0)
                                switch sendFeedback {
                                case .idle:
                                    Label("设置定位", systemImage: "location.circle.fill")
                                case .sending:
                                    HStack(spacing: 8) {
                                        ProgressView()
                                            .controlSize(.small)
                                            .tint(.white)
                                        Text("正在发送")
                                    }
                                case .sent:
                                    Label("已发送", systemImage: "checkmark.circle.fill")
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .font(.headline)
                        }
                        .buttonStyle(.glassProminent).controlSize(.large)
                        .disabled(!bluetooth.canSendLocation || !model.selection.isValid || model.isSettlingMapSelection || sendFeedback == .sending)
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
                .safeAreaPadding(.horizontal, 21).padding(.top, 8).padding(.bottom, 6)
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showDevices) { DeviceView() }
            .onChange(of: bluetooth.state) { _, state in
                guard state == .ready, !showDevices else { return }
                showConnectedNotice()
            }
            .onChange(of: bluetooth.deliveryConfirmationCount) { _, count in
                guard sendFeedback == .sending, count > sendBaselineConfirmation else { return }
                completeSendFeedback()
            }
            .onChange(of: bluetooth.canSendLocation) { _, canSend in
                if !canSend { resetSendFeedback() }
            }
            .onChange(of: model.selection.id) { _, _ in
                resetSendFeedback()
            }
            .onChange(of: model.isSettlingMapSelection) { _, settling in
                if settling { resetSendFeedback() }
            }
            .onDisappear {
                connectionNoticeTask?.cancel()
                sendFeedbackTask?.cancel()
            }
        }
    }

    private func triggerSendLocation() {
        guard sendFeedback != .sending else { return }
        let baseline = bluetooth.deliveryConfirmationCount
        guard model.sendSelection() else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        sendFeedbackTask?.cancel()
        sendBaselineConfirmation = baseline
        sendStartedAt = Date()
        withAnimation(.easeInOut(duration: 0.18)) {
            sendFeedback = .sending
        }
        if bluetooth.deliveryConfirmationCount > baseline {
            completeSendFeedback()
            return
        }
        sendFeedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(2_500))
            guard !Task.isCancelled, sendFeedback == .sending else { return }
            if bluetooth.delivery == .submitted {
                completeSendFeedback()
            } else {
                resetSendFeedback()
            }
        }
    }

    private func completeSendFeedback() {
        sendFeedbackTask?.cancel()
        let elapsed = Date().timeIntervalSince(sendStartedAt ?? Date())
        let remainingSpinnerMs = max(0, Int(((0.35 - elapsed) * 1_000).rounded(.up)))
        sendFeedbackTask = Task { @MainActor in
            if remainingSpinnerMs > 0 {
                try? await Task.sleep(for: .milliseconds(remainingSpinnerMs))
                guard !Task.isCancelled, sendFeedback == .sending else { return }
            }
            withAnimation(.easeInOut(duration: 0.18)) {
                sendFeedback = .sent
            }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            try? await Task.sleep(for: .milliseconds(1_800))
            guard !Task.isCancelled, sendFeedback == .sent else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                sendFeedback = .idle
            }
        }
    }

    private func resetSendFeedback() {
        sendFeedbackTask?.cancel()
        sendFeedbackTask = nil
        sendStartedAt = nil
        guard sendFeedback != .idle else { return }
        withAnimation(.easeInOut(duration: 0.15)) {
            sendFeedback = .idle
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
