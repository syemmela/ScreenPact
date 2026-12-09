import DeviceActivity
import SwiftUI

/// Must match the identical declaration in ScreenPact/Sources/Views/MyLimits/DeviceActivityReportContext.swift —
/// the app requests this context, the extension renders it, so the raw value has to agree.
extension DeviceActivityReport.Context {
    static let totalActivity = Self("Total Activity")
}

struct TotalActivityScene: DeviceActivityReportScene {
    let context: DeviceActivityReport.Context = .totalActivity
    let content: (TotalActivityView.Configuration) -> TotalActivityView = TotalActivityView.init

    func makeConfiguration(representing data: DeviceActivityResults<DeviceActivityData>) async -> TotalActivityView.Configuration {
        var totalDuration: TimeInterval = 0
        var byApp: [String: TimeInterval] = [:]

        for await activityData in data {
            for await segment in activityData.activitySegments {
                totalDuration += segment.totalActivityDuration
                for await category in segment.categories {
                    for await app in category.applications {
                        let name = app.application.localizedDisplayName ?? "Unknown"
                        byApp[name, default: 0] += app.totalActivityDuration
                    }
                }
            }
        }

        let topApps = byApp
            .sorted { $0.value > $1.value }
            .prefix(5)
            .map { TotalActivityView.AppUsage(name: $0.key, duration: $0.value) }

        return TotalActivityView.Configuration(totalDuration: totalDuration, topApps: Array(topApps))
    }
}
