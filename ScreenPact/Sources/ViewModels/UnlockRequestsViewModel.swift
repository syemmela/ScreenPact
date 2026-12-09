import Foundation
import FirebaseFirestore

@MainActor
final class UnlockRequestsViewModel: ObservableObject {
    @Published private(set) var incomingRequests: [UnlockRequest] = []
    @Published private(set) var requesterNames: [String: String] = [:]
    @Published private(set) var pendingDrafts: [UnlockRequestDraft] = []
    @Published var errorMessage: String?

    private let firestore = FirestoreService.shared
    private var listener: ListenerRegistration?
    private let myUid: String

    init(myUid: String) {
        self.myUid = myUid
        listener = firestore.observeIncomingUnlockRequests(toFriendUid: myUid) { [weak self] requests in
            self?.incomingRequests = requests
            Task { @MainActor in await self?.loadRequesterNames(for: requests) }
        }
        refreshDrafts()
    }

    deinit {
        listener?.remove()
    }

    /// The ShieldAction extension can only write to the App Group, not Firestore — the main app
    /// drains that queue here whenever it's active.
    func refreshDrafts() {
        pendingDrafts = AppGroupStore.shared.pendingShieldRequests
    }

    func send(_ draft: UnlockRequestDraft, toFriendUid: String) async {
        do {
            try await firestore.createUnlockRequest(
                fromUid: myUid, toFriendUid: toFriendUid,
                groupId: draft.groupId, groupName: draft.groupName, extraMinutes: draft.extraMinutes
            )
            AppGroupStore.shared.clearPendingRequest(id: draft.id)
            refreshDrafts()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func dismissDraft(_ draft: UnlockRequestDraft) {
        AppGroupStore.shared.clearPendingRequest(id: draft.id)
        refreshDrafts()
    }

    func approve(_ request: UnlockRequest) async {
        guard let id = request.id else { return }
        try? await firestore.resolveUnlockRequest(fromUid: request.fromUid, requestId: id, approve: true)
    }

    func deny(_ request: UnlockRequest) async {
        guard let id = request.id else { return }
        try? await firestore.resolveUnlockRequest(fromUid: request.fromUid, requestId: id, approve: false)
    }

    private func loadRequesterNames(for requests: [UnlockRequest]) async {
        for uid in Set(requests.map(\.fromUid)) where requesterNames[uid] == nil {
            if let user = try? await firestore.fetchUser(uid: uid) {
                requesterNames[uid] = user.displayName
            }
        }
    }
}
