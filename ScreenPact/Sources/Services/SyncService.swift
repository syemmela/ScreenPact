import Foundation

/// Uploads device-local state (App Group) to Firestore. Extensions can't do network calls
/// reliably, so they just write to the App Group and this runs in the main app — on group/limit
/// changes, app foreground, and a periodic background refresh task.
@MainActor
final class SyncService {
    static let shared = SyncService()
    private let firestore = FirestoreService.shared

    func syncNow(uid: String) async {
        let groups = AppGroupStore.shared.groups
        let progress = AppGroupStore.shared.todayProgress
        try? await firestore.syncGroups(uid: uid, groups: groups)
        try? await firestore.uploadProgress(uid: uid, groups: groups, progress: progress)
    }
}
