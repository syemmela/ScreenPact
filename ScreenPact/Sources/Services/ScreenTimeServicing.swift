import Foundation

enum ScreenTimeAuthStatus {
    case notDetermined, approved, denied
}

/// Abstraction over FamilyControls/ManagedSettings/DeviceActivity so the Simulator (where none
/// of those frameworks function) can run against MockScreenTimeService instead.
@MainActor
protocol ScreenTimeServicing: AnyObject {
    var authorizationStatus: ScreenTimeAuthStatus { get }
    func requestAuthorization() async throws
    func startMonitoring(groups: [TrackedGroup]) throws
    func stopMonitoring()
    func clearShield(groupId: String)
}

enum ScreenTimeServiceFactory {
    @MainActor static func make() -> ScreenTimeServicing {
        #if targetEnvironment(simulator)
        return MockScreenTimeService.shared
        #else
        return ScreenTimeService.shared
        #endif
    }
}
