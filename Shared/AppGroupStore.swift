import Foundation

/// Single point of access to the App Group container shared by the main app and all 4 extensions.
final class AppGroupStore {
    static let shared = AppGroupStore()

    private let defaults: UserDefaults

    private enum Key {
        static let groups = "groups"
        static let progress = "todayProgress"
        static let pendingRequests = "pendingShieldRequests"
    }

    private init() {
        guard let d = UserDefaults(suiteName: AppGroupConfig.suiteName) else {
            fatalError("App Group \(AppGroupConfig.suiteName) is missing from entitlements")
        }
        defaults = d
    }

    var groups: [TrackedGroup] {
        get { decode([TrackedGroup].self, key: Key.groups) ?? [] }
        set { encode(newValue, key: Key.groups) }
    }

    var todayProgress: [String: ProgressStep] {
        get { decode([String: ProgressStep].self, key: Key.progress) ?? [:] }
        set { encode(newValue, key: Key.progress) }
    }

    var pendingShieldRequests: [UnlockRequestDraft] {
        get { decode([UnlockRequestDraft].self, key: Key.pendingRequests) ?? [] }
        set { encode(newValue, key: Key.pendingRequests) }
    }

    func appendPendingRequest(_ request: UnlockRequestDraft) {
        pendingShieldRequests += [request]
    }

    func clearPendingRequest(id: String) {
        pendingShieldRequests = pendingShieldRequests.filter { $0.id != id }
    }

    func group(withId id: String) -> TrackedGroup? {
        groups.first { $0.id == id }
    }

    private func decode<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func encode<T: Encodable>(_ value: T, key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }
}
