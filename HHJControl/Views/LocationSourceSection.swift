import CoreLocation
import SwiftUI

struct LocationSourceSection: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var source = "正在获取…"
    @State private var timestamp: Date?

    var body: some View {
        Section {
            LabeledContent("定位来源", value: source)
                .task(id: scenePhase) {
                    guard scenePhase == .active else { return }
                    await observeSource()
                }
            if let timestamp {
                LabeledContent("采样时间") {
                    Text(timestamp, format: .dateTime.month().day().hour().minute().second())
                        .monospacedDigit()
                }
            }
        } header: {
            Text("系统定位")
        } footer: {
            Text("来源由 iOS 报告。外接设备标记无法区分具体配件。")
        }
    }

    private func observeSource() async {
        source = "正在获取…"
        timestamp = nil
        do {
            for try await update in CLLocationUpdate.liveUpdates() {
                guard !Task.isCancelled else { return }
                if update.authorizationDeniedGlobally {
                    source = "系统定位已关闭"
                } else if update.authorizationRestricted || update.authorizationDenied {
                    source = "定位权限受限"
                } else if let fix = update.location, fix.horizontalAccuracy >= 0 {
                    if let previous = timestamp, fix.timestamp < previous { continue }
                    timestamp = fix.timestamp
                    if let info = fix.sourceInformation {
                        if info.isSimulatedBySoftware {
                            source = "软件模拟"
                        } else {
                            source = info.isProducedByAccessory ? "外接设备" : "未标记为外接设备"
                        }
                    } else {
                        source = "系统未提供来源"
                    }
                    continue
                } else if update.locationUnavailable {
                    source = "暂时无法定位"
                } else {
                    continue
                }
                timestamp = nil
            }
        } catch {
            guard !Task.isCancelled else { return }
            source = "暂时无法获取来源"
            timestamp = nil
        }
    }
}
