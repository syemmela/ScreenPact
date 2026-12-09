import DeviceActivity
import SwiftUI

/// Named `ReportExtension` (not `DeviceActivityReportExtension`) to avoid colliding with the
/// framework protocol of the same name when both are referenced unqualified in this file.
@main
struct ReportExtension: DeviceActivityReportExtension {
    var body: some DeviceActivityReportScene {
        TotalActivityScene()
    }
}
