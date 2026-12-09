import Foundation

/// Simulator-safe stand-in. FamilyControls/DeviceActivity don't run in the Simulator, so this
/// fakes authorization and generates a random coarse progress step per group on "start" —
/// enough to exercise the UI and friend-facing progress features without a device.
@MainActor
final class MockScreenTimeService: ScreenTimeServicing {
    static let shared = MockScreenTimeService()

    private(set) var authorizationStatus: ScreenTimeAuthStatus = .notDetermined

    func requestAuthorization() async throws {
        try await Task.sleep(nanoseconds: 300_000_000)
        authorizationStatus = .approved
    }

    func startMonitoring(groups: [TrackedGroup]) throws {
        var progress = AppGroupStore.shared.todayProgress
        for group in groups {
            let fakeMinutes = Int.random(in: 0...max(group.dailyLimitMinutes, 1))
            progress[group.id] = ProgressStep(
                step: fakeMinutes - (fakeMinutes % 15),
                limitHit: fakeMinutes >= group.dailyLimitMinutes,
                limitMinutes: group.dailyLimitMinutes,
                date: ProgressStep.todayString()
            )
        }
        AppGroupStore.shared.todayProgress = progress
    }

    func stopMonitoring() {}

    func clearShield(groupId: String) {
        var progress = AppGroupStore.shared.todayProgress
        if var p = progress[groupId] {
            p.limitHit = false
            progress[groupId] = p
        }
        AppGroupStore.shared.todayProgress = progress
    }
}
