import Foundation
import SwiftUI

struct DeviceView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var bluetooth: HHJBluetoothController
    @State private var connectingDeviceID: UUID?

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("选择设备").font(.headline)
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 12)

            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    Label(
                        bluetooth.canSendLocation ? "设备已连接" : bluetooth.state.title,
                        systemImage: bluetooth.canSendLocation ? "checkmark.seal.fill" : "antenna.radiowaves.left.and.right"
                    )
                    .font(.headline)
                    .foregroundStyle(bluetooth.canSendLocation ? .green : .primary)

                    Spacer()

                    if bluetooth.connectedIdentifier != nil {
                        Button("断开", role: .destructive) { bluetooth.disconnect() }
                        if case .failed = bluetooth.state, bluetooth.canRetryAuthentication {
                            Button("重新认证") { bluetooth.retryAuthentication() }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    Color(uiColor: .secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                )

                if !bluetooth.canSendLocation {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("附近设备")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)

                        if bluetooth.devices.isEmpty {
                            HStack(spacing: 10) {
                                if bluetooth.state == .scanning {
                                    ProgressView()
                                        .controlSize(.small)
                                }
                                Text(emptyDeviceMessage)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if bluetooth.state != .scanning {
                                    Button("重新扫描") { bluetooth.startScanning() }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            .background(
                                Color(uiColor: .secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                            )
                        } else {
                            ScrollView {
                                LazyVStack(spacing: 0) {
                                    ForEach(bluetooth.devices) { device in
                                        let isConnectingRow = connectingDeviceID == device.id && isConnectingState
                                        Button {
                                            connectingDeviceID = device.id
                                            bluetooth.connect(to: device.id)
                                        } label: {
                                            HStack(spacing: 12) {
                                                Text(device.name)
                                                    .font(.body)
                                                    .foregroundStyle(.primary)
                                                Spacer()
                                                if isConnectingRow {
                                                    ProgressView()
                                                        .controlSize(.small)
                                                } else {
                                                    SignalStrengthIcon(rssi: device.rssi)
                                                }
                                            }
                                            .padding(.horizontal, 16)
                                            .padding(.vertical, 13)
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        if device.id != bluetooth.devices.last?.id {
                                            Divider()
                                                .padding(.leading, 16)
                                        }
                                    }
                                }
                            }
                            .scrollEdgeEffectStyle(.soft, for: .all)
                            .frame(maxHeight: 280)
                            .background(
                                Color(uiColor: .secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                            )
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .presentationDetents([.height(presentationHeight)])
        .onAppear(perform: beginScanningIfNeeded)
        .onChange(of: bluetooth.state) { _, state in
            if !isConnectingState {
                connectingDeviceID = nil
            }
            guard state == .ready else { return }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1_500))
                if bluetooth.state == .ready { dismiss() }
            }
        }
    }

    private var isConnectingState: Bool {
        switch bluetooth.state {
        case .connecting, .discovering, .authenticating, .reconnecting:
            return true
        default:
            return false
        }
    }

    private func beginScanningIfNeeded() {
        switch bluetooth.state {
        case .scanning, .connecting, .discovering, .authenticating, .ready, .reconnecting:
            break
        case .idle, .bluetoothUnavailable:
            bluetooth.startScanning()
        case .failed:
            break
        }
    }

    private var presentationHeight: CGFloat {
        guard !bluetooth.canSendLocation else { return 180 }

        let visibleRows = max(1, min(bluetooth.devices.count, 6))
        return min(580, 215 + CGFloat(visibleRows) * 48)
    }

    private var emptyDeviceMessage: String {
        if bluetooth.state == .scanning { return "正在查找设备…" }
        if case .failed = bluetooth.state { return "连接失败" }
        return "暂未发现设备"
    }
}

private struct SignalStrengthIcon: View {
    let rssi: Int

    private var strength: Double {
        if rssi >= -55 { return 1.0 }
        if rssi >= -70 { return 0.75 }
        if rssi >= -85 { return 0.5 }
        return 0.25
    }

    private var color: Color {
        if rssi >= -65 { return .green }
        if rssi >= -80 { return .orange }
        return .secondary
    }

    var body: some View {
        Image(systemName: "cellularbars", variableValue: strength)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color)
            .accessibilityLabel("信号 \(rssi) dBm")
    }
}

struct AdvancedView: View {
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var bluetooth: HHJBluetoothController
    @State private var showEditor = false
    @State private var returnToMap = false

    var body: some View {
        NavigationStack {
            Form {
                Section("当前选点") {
                    LabeledContent("纬度", value: CoordinateLabel.latitude(model.selection.wgs84Latitude))
                    LabeledContent("经度", value: CoordinateLabel.longitude(model.selection.wgs84Longitude))
                    LabeledContent("海拔", value: String(format: "%.1f", model.selection.altitude))
                    Button("手动设置") { showEditor = true }
                }

                Section("设备") {
                    LabeledContent("连接状态", value: bluetooth.canSendLocation ? "已连接" : bluetooth.state.title)
                    if bluetooth.connectedIdentifier != nil {
                        Button("断开连接", role: .destructive) { bluetooth.disconnect() }
                        if !bluetooth.canSendLocation {
                            Button("重新认证") { bluetooth.retryAuthentication() }
                        }
                    }
                }

                Section("设置") {
                    Button {
                        if let url = URL(string: "shortcuts://") {
                            openURL(url)
                        }
                    } label: {
                        Label("快捷指令", systemImage: "wand.and.stars")
                    }

                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label("权限与关于", systemImage: "gearshape")
                    }
                }
            }
            .scrollEdgeEffectStyle(.soft, for: .all)
            .navigationTitle("高级")
            .sheet(isPresented: $showEditor, onDismiss: {
                if returnToMap {
                    returnToMap = false
                    model.selectedTab = .location
                }
            }) {
                CoordinateEditorView(
                    selection: $model.selection,
                    mapCoordinateReference: model.mapCoordinateReference
                ) {
                    model.refreshSelectionDetails()
                    model.mapRequestID = UUID()
                    returnToMap = true
                }
            }
        }
    }
}
