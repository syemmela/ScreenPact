import Foundation
import FirebaseFirestore

@MainActor
final class FriendProgressViewModel: ObservableObject {
    @Published private(set) var groups: [RemoteGroup] = []
    @Published private(set) var progress: DailyProgress?
    /// What I (myUid) am allowed to do to this friend's limits — drives whether "suggest"/"set" UI shows.
    @Published private(set) var myPermissionOverFriend: PermissionLevel = .view
    /// What this friend is allowed to do to MY limits — I control this.
    @Published private(set) var friendsPermissionOverMe: PermissionLevel = .view
    @Published var errorMessage: String?

    private let firestore = FirestoreService.shared
    private let myUid: String
    private let friendUid: String
    private let friendshipId: String
    private var groupsListener: ListenerRegistration?
    private var progressListener: ListenerRegistration?
    private var myPermissionListener: ListenerRegistration?
    private var friendsPermissionListener: ListenerRegistration?

    init(myUid: String, friendUid: String) {
        self.myUid = myUid
        self.friendUid = friendUid
        self.friendshipId = Friendship.documentId(myUid, friendUid)

        groupsListener = firestore.observeGroups(for: friendUid) { [weak self] groups in
            self?.groups = groups
        }
        progressListener = firestore.observeTodayProgress(for: friendUid) { [weak self] progress in
            self?.progress = progress
        }
        myPermissionListener = firestore.observePermission(friendshipId: friendshipId, granteeUid: myUid) { [weak self] level in
            self?.myPermissionOverFriend = level
        }
        friendsPermissionListener = firestore.observePermission(friendshipId: friendshipId, granteeUid: friendUid) { [weak self] level in
            self?.friendsPermissionOverMe = level
        }
    }

    deinit {
        groupsListener?.remove()
        progressListener?.remove()
        myPermissionListener?.remove()
        friendsPermissionListener?.remove()
    }

    struct Row: Identifiable {
        var id: String
        var name: String
        var step: Int
        var limitMinutes: Int
        var limitHit: Bool
    }

    var rows: [Row] {
        groups.compactMap { group in
            guard let id = group.id else { return nil }
            let groupProgress = progress?.groups[id]
            return Row(
                id: id,
                name: group.name,
                step: groupProgress?.step ?? 0,
                limitMinutes: group.dailyLimitMinutes,
                limitHit: groupProgress?.limitHit ?? false
            )
        }
    }

    var streak: Int { progress?.streak ?? 0 }

    func setFriendsPermissionOverMe(_ level: PermissionLevel) async {
        do {
            try await firestore.setPermission(friendshipId: friendshipId, granteeUid: friendUid, level: level)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Suggests or directly sets a new limit on one of the friend's existing groups, depending
    /// on the permission they've granted me. Can't create a brand-new group remotely — only the
    /// owner can pick apps for a group, since tokens are device-local.
    func changeLimit(groupId: String, groupName: String, minutes: Int) async {
        do {
            switch myPermissionOverFriend {
            case .set:
                try await firestore.setGroupLimitDirectly(forUid: friendUid, groupId: groupId, dailyLimitMinutes: minutes, updatedBy: myUid)
            case .suggest:
                try await firestore.createProposal(forUid: friendUid, fromUid: myUid, groupId: groupId, groupName: groupName, dailyLimitMinutes: minutes)
            case .view:
                break
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
