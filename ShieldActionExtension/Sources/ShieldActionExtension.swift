import ManagedSettings
import FamilyControls
import Foundation

class ShieldActionExtension: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(to: action, groupId: groupContaining { $0.applicationTokens.contains(application) }, completionHandler: completionHandler)
    }

    override func handle(action: ShieldAction, for category: ActivityCategoryToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(to: action, groupId: groupContaining { $0.categoryTokens.contains(category) }, completionHandler: completionHandler)
    }

    override func handle(action: ShieldAction, for webDomain: WebDomainToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(to: action, groupId: groupContaining { $0.webDomainTokens.contains(webDomain) }, completionHandler: completionHandler)
    }

    private func respond(to action: ShieldAction, groupId: String?, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        switch action {
        case .primaryButtonPressed:
            completionHandler(.close)
        case .secondaryButtonPressed:
            if let groupId, let group = AppGroupStore.shared.group(withId: groupId) {
                AppGroupStore.shared.appendPendingRequest(UnlockRequestDraft(groupId: group.id, groupName: group.name))
            }
            completionHandler(.close)
        @unknown default:
            completionHandler(.close)
        }
    }

    private func groupContaining(_ matches: (FamilyActivitySelection) -> Bool) -> String? {
        AppGroupStore.shared.groups.first {
            guard let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: $0.selectionData) else { return false }
            return matches(selection)
        }?.id
    }
}
