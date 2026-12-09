import Foundation
import FamilyControls
import ManagedSettings
import DeviceActivity

/// Real implementation. Only functions on a physical device with Family Controls authorization —
/// the Simulator has no Screen Time daemon, so FamilyControls calls here throw or no-op there.
/// Coarse progress steps synced here must line up with the thresholds the DeviceActivityMonitor
/// extension actually schedules — kept in one place (`progressSteps`) so they can't drift apart.
@MainActor
final class ScreenTimeService: ScreenTimeServicing {
    static let shared = ScreenTimeService()

    static let progressSteps = [15, 30, 45, 60, 90, 120, 150, 180, 240]

    private let center = AuthorizationCenter.shared
    private let activityCenter = DeviceActivityCenter()

    var authorizationStatus: ScreenTimeAuthStatus {
        switch center.authorizationStatus {
        case .approved: return .approved
        case .denied: return .denied
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }

    func requestAuthorization() async throws {
        try await center.requestAuthorization(for: .individual)
    }

    func startMonitoring(groups: [TrackedGroup]) throws {
        activityCenter.stopMonitoring()
        let schedule = DeviceActivitySchedule(
            intervalStart: DateComponents(hour: 0, minute: 0),
            intervalEnd: DateComponents(hour: 23, minute: 59),
            repeats: true
        )
        for group in groups {
            guard let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: group.selectionData) else { continue }
            var minuteMarks = Set(Self.progressSteps.filter { $0 <= group.dailyLimitMinutes })
            minuteMarks.insert(group.dailyLimitMinutes)

            var events: [DeviceActivityEvent.Name: DeviceActivityEvent] = [:]
            for minutes in minuteMarks {
                events[DeviceActivityEvent.Name("\(group.id)__\(minutes)")] = DeviceActivityEvent(
                    applications: selection.applicationTokens,
                    categories: selection.categoryTokens,
                    webDomains: selection.webDomainTokens,
                    threshold: DateComponents(minute: minutes)
                )
            }
            try activityCenter.startMonitoring(DeviceActivityName(group.id), during: schedule, events: events)
        }
    }

    func stopMonitoring() {
        activityCenter.stopMonitoring()
    }

    func clearShield(groupId: String) {
        let store = ManagedSettingsStore(named: ManagedSettingsStore.Name(groupId))
        store.shield.applications = nil
        store.shield.applicationCategories = nil
        store.shield.webDomains = nil
    }
}
