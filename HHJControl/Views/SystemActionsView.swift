import SwiftUI
import UIKit

struct SystemActionsView: View {
    @State private var locationMessage: String?
    @State private var airplaneMessage: String?
    @State private var checking = false

    var body: some View {
        Form {
            Section {
                Button {
                    Task { await openSettings(airplane: false) }
                } label: {
                    Label("打开定位服务", systemImage: "location")
                }
                if let locationMessage {
                    Text(locationMessage).font(.footnote).foregroundStyle(.secondary)
                }
                Menu("尝试其他入口") {
                    Button("iOS 26 设置路径") {
                        Task { await openSettings(airplane: false, route: locationRoutes[0]) }
                    }
                    Button("传统设置路径") {
                        Task { await openSettings(airplane: false, route: locationRoutes[1]) }
                    }
                }
            } header: {
                Text("定位服务")
            } footer: {
                Text("如果只打开了设置首页，请进入“隐私与安全性 → 定位服务”。")
            }

            Section {
                Button("开启飞行模式", systemImage: "airplane") { requestAirplane(true) }
                    .disabled(checking)
                Button("关闭飞行模式", systemImage: "airplane.slash") { requestAirplane(false) }
                    .disabled(checking)
                if let airplaneMessage {
                    Text(airplaneMessage).font(.footnote).foregroundStyle(.secondary)
                }
                Button("前往设置手动切换", systemImage: "gear") {
                    Task { await openSettings(airplane: true) }
                }
            } header: {
                Text("飞行模式")
            } footer: {
                Text("开启后蜂窝网络会断开，Wi-Fi 和蓝牙可能受影响。请留意尾插连接状态。")
            }
        }
        .navigationTitle("系统快捷操作")
        .navigationBarTitleDisplayMode(.inline)
    }

    private let locationRoutes = [
        "settings-navigation://com.apple.Settings.PrivacyAndSecurity/LOCATION",
        "prefs:root=Privacy&path=LOCATION"
    ]

    private func openSettings(airplane: Bool, route: String? = nil) async {
        var urls: [URL] = []
        if let route, let url = URL(string: route) {
            urls.append(url)
        } else {
            if let native = HHJSettingsDestination(airplane) { urls.append(native) }
            let paths = airplane ? ["prefs:root=ROOT#AIRPLANE_MODE", "App-prefs:root=AIRPLANE_MODE"] : locationRoutes
            for path in paths {
                if let url = URL(string: path), !urls.contains(url) { urls.append(url) }
            }
        }
        if !airplane { locationMessage = nil }
        for url in urls {
            if await UIApplication.shared.open(url, options: [:]) { return }
        }
        if airplane {
            airplaneMessage = "无法打开设置，请在控制中心切换飞行模式。"
        } else {
            locationMessage = "系统未接受跳转请求，请尝试其他入口。"
        }
    }

    private func requestAirplane(_ enabled: Bool) {
        guard !checking else { return }
        guard HHJRequestAirplaneMode(enabled) else {
            airplaneMessage = "系统接口不可用，请在控制中心手动切换。"
            return
        }
        checking = true
        airplaneMessage = "正在读取飞行模式状态…"
        Task { @MainActor in
            defer { checking = false }
            for _ in 0..<4 {
                try? await Task.sleep(for: .milliseconds(500))
                if HHJReadAirplaneMode()?.boolValue == enabled {
                    airplaneMessage = enabled ? "系统回读：已开启" : "系统回读：已关闭"
                    return
                }
            }
            airplaneMessage = "未能确认切换结果，请在控制中心查看。"
        }
    }
}
