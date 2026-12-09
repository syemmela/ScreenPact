import DeviceActivity
import SwiftUI

/// Must match the identical declaration in DeviceActivityReportExtension/Sources/TotalActivityScene.swift —
/// the app requests this context, the extension renders it, so the raw value has to agree.
extension DeviceActivityReport.Context {
    static let totalActivity = Self("Total Activity")
}
