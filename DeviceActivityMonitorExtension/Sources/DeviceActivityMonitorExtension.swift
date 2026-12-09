import DeviceActivity
import FamilyControls
import ManagedSettings
import Foundation

/// Fires at midnight (intervalDidStart) to clear yesterday's shield + progress, and at each
/// 15-minute threshold event scheduled by ScreenTimeService. Keep this extension minimal —
/// it runs under tight memory limits and has no reliable network access.
class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        guard let group = AppGroupStore.shared.group(withId: activity.rawValue) else { return }

        let store = managedSettingsStore(for: group.id)
        store.shield.applications = nil
        store.shield.applicationCategories = nil
        store.shield.webDomains = nil

        var progress = AppGroupStore.shared.todayProgress
        progress[group.id] = ProgressStep(step: 0, limitHit: false, limitMinutes: group.dailyLimitMinutes, date: ProgressStep.todayString())
        AppGroupStore.shared.todayProgress = progress
    }

    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
        guard let (groupId, minutes) = parseEventName(event),
              let group = AppGroupStore.shared.group(withId: groupId),
              let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: group.selectionData) else { return }

        let hitLimit = minutes >= group.dailyLimitMinutes

        var progress = AppGroupStore.shared.todayProgress
        progress[groupId] = ProgressStep(step: minutes, limitHit: hitLimit, limitMinutes: group.dailyLimitMinutes, date: ProgressStep.todayString())
        AppGroupStore.shared.todayProgress = progress

        if hitLimit {
            let store = managedSettingsStore(for: groupId)
            store.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
            store.shield.applicationCategories = selection.categoryTokens.isEmpty ? nil : .specific(selection.categoryTokens)
            store.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
        }
    }

    /// One named store per group — a single shared store would have each group's shield
    /// overwrite the last when their events fire independently.
    private func managedSettingsStore(for groupId: String) -> ManagedSettingsStore {
        ManagedSettingsStore(named: ManagedSettingsStore.Name(groupId))
    }

    private func parseEventName(_ event: DeviceActivityEvent.Name) -> (groupId: String, minutes: Int)? {
        let parts = event.rawValue.split(separator: "__")
        guard parts.count == 2, let minutes = Int(parts[1]) else { return nil }
        return (String(parts[0]), minutes)
    }
}
