import Foundation
import FirebaseFirestore

enum FirestoreError: LocalizedError {
    case usernameTaken
    case userNotFound
    case alreadyFriends

    var errorDescription: String? {
        switch self {
        case .usernameTaken: return "That username is already taken."
        case .userNotFound: return "No user found with that username."
        case .alreadyFriends: return "You're already friends (or a request is pending)."
        }
    }
}

final class FirestoreService {
    static let shared = FirestoreService()
    private let db = Firestore.firestore()

    // MARK: Users

    func fetchUser(uid: String) async throws -> AppUser? {
        let snapshot = try await db.collection("users").document(uid).getDocument()
        guard snapshot.exists else { return nil }
        return try snapshot.data(as: AppUser.self)
    }

    /// Reserves `username -> uid` and creates the user doc atomically so two signups can't claim the same name.
    func createUser(uid: String, username: String, displayName: String) async throws {
        let usernameRef = db.collection("usernames").document(username.lowercased())
        let userRef = db.collection("users").document(uid)

        try await db.runTransaction { transaction, errorPointer in
            if (try? transaction.getDocument(usernameRef))?.exists == true {
                errorPointer?.pointee = FirestoreError.usernameTaken as NSError
                return nil
            }
            transaction.setData(["uid": uid], forDocument: usernameRef)
            transaction.setData([
                "username": username.lowercased(),
                "displayName": displayName,
                "createdAt": FieldValue.serverTimestamp()
            ], forDocument: userRef)
            return nil
        }
    }

    func registerFCMToken(uid: String, token: String) async throws {
        try await db.collection("users").document(uid).updateData([
            "fcmTokens": FieldValue.arrayUnion([token])
        ])
    }

    func findUser(byUsername username: String) async throws -> AppUser {
        let usernameDoc = try await db.collection("usernames").document(username.lowercased()).getDocument()
        guard let uid = usernameDoc.data()?["uid"] as? String else { throw FirestoreError.userNotFound }
        guard let user = try await fetchUser(uid: uid) else { throw FirestoreError.userNotFound }
        return user
    }

    // MARK: Friendships

    func sendFriendRequest(from myUid: String, toUid: String) async throws {
        let id = Friendship.documentId(myUid, toUid)
        let ref = db.collection("friendships").document(id)
        if (try await ref.getDocument()).exists {
            throw FirestoreError.alreadyFriends
        }
        try await ref.setData([
            "uids": [myUid, toUid],
            "status": "pending",
            "requestedBy": myUid,
            "createdAt": FieldValue.serverTimestamp()
        ])
    }

    func acceptFriendRequest(id: String) async throws {
        try await db.collection("friendships").document(id).updateData([
            "status": "accepted",
            "acceptedAt": FieldValue.serverTimestamp()
        ])
    }

    func removeFriendship(id: String) async throws {
        try await db.collection("friendships").document(id).delete()
    }

    func observeFriendships(for uid: String, onChange: @escaping ([Friendship]) -> Void) -> ListenerRegistration {
        db.collection("friendships")
            .whereField("uids", arrayContains: uid)
            .addSnapshotListener { snapshot, _ in
                let friendships = snapshot?.documents.compactMap { try? $0.data(as: Friendship.self) } ?? []
                onChange(friendships)
            }
    }

    // MARK: Groups + progress (coarse, synced from the App Group — never raw usage data)

    func syncGroups(uid: String, groups: [TrackedGroup]) async throws {
        let collection = db.collection("groups").document(uid).collection("items")
        let batch = db.batch()
        for group in groups {
            batch.setData([
                "name": group.name,
                "dailyLimitMinutes": group.dailyLimitMinutes,
                "colorHex": group.colorHex
            ], forDocument: collection.document(group.id), merge: true)
        }
        try await batch.commit()
    }

    func observeGroups(for uid: String, onChange: @escaping ([RemoteGroup]) -> Void) -> ListenerRegistration {
        db.collection("groups").document(uid).collection("items")
            .addSnapshotListener { snapshot, _ in
                let groups = snapshot?.documents.compactMap { try? $0.data(as: RemoteGroup.self) } ?? []
                onChange(groups)
            }
    }

    /// Writes today's coarse progress + rolls the streak forward from yesterday's result.
    /// ponytail: streak is provisional until the day ends — a limit hit later today can still
    /// drop it to 0 on the next sync. Good enough for friend-facing display; a scheduled
    /// midnight finalize job would be the fix if exact historical streaks matter.
    func uploadProgress(uid: String, groups: [TrackedGroup], progress: [String: ProgressStep]) async throws {
        let today = ProgressStep.todayString()
        let yesterday = Self.dateString(daysAgo: 1)

        let yesterdayDoc = try await db.collection("progress").document(uid).collection("daily").document(yesterday).getDocument()
        let pastStreak = yesterdayDoc.data()?["streak"] as? Int ?? 0
        let allGroupsUnderLimit = groups.allSatisfy { progress[$0.id]?.limitHit != true }
        let streak = allGroupsUnderLimit ? pastStreak + 1 : 0

        var groupsPayload: [String: Any] = [:]
        for group in groups {
            guard let p = progress[group.id] else { continue }
            groupsPayload[group.id] = [
                "name": group.name,
                "step": p.step,
                "limitHit": p.limitHit,
                "limitMinutes": p.limitMinutes
            ]
        }

        try await db.collection("progress").document(uid).collection("daily").document(today).setData([
            "groups": groupsPayload,
            "streak": streak,
            "date": today
        ], merge: true)
    }

    func observeTodayProgress(for uid: String, onChange: @escaping (DailyProgress?) -> Void) -> ListenerRegistration {
        db.collection("progress").document(uid).collection("daily").document(ProgressStep.todayString())
            .addSnapshotListener { snapshot, _ in
                onChange(try? snapshot?.data(as: DailyProgress.self))
            }
    }

    func setGroupLimitDirectly(forUid uid: String, groupId: String, dailyLimitMinutes: Int, updatedBy: String) async throws {
        try await db.collection("groups").document(uid).collection("items").document(groupId).setData([
            "dailyLimitMinutes": dailyLimitMinutes,
            "updatedBy": updatedBy,
            "updatedAt": FieldValue.serverTimestamp()
        ], merge: true)
    }

    // MARK: Permissions — what `granteeUid` is allowed to do to the OTHER person in the friendship

    func setPermission(friendshipId: String, granteeUid: String, level: PermissionLevel) async throws {
        try await db.collection("friendships").document(friendshipId).collection("permissions").document(granteeUid)
            .setData(["level": level.rawValue, "updatedAt": FieldValue.serverTimestamp()])
    }

    func observePermission(friendshipId: String, granteeUid: String, onChange: @escaping (PermissionLevel) -> Void) -> ListenerRegistration {
        db.collection("friendships").document(friendshipId).collection("permissions").document(granteeUid)
            .addSnapshotListener { snapshot, _ in
                let raw = snapshot?.data()?["level"] as? String ?? PermissionLevel.view.rawValue
                onChange(PermissionLevel(rawValue: raw) ?? .view)
            }
    }

    // MARK: Limit proposals

    func createProposal(forUid uid: String, fromUid: String, groupId: String, groupName: String, dailyLimitMinutes: Int) async throws {
        try await db.collection("limitProposals").document(uid).collection("items").addDocument(data: [
            "fromUid": fromUid,
            "groupId": groupId,
            "groupName": groupName,
            "dailyLimitMinutes": dailyLimitMinutes,
            "status": "pending",
            "createdAt": FieldValue.serverTimestamp()
        ])
    }

    func observeProposals(for uid: String, onChange: @escaping ([LimitProposal]) -> Void) -> ListenerRegistration {
        db.collection("limitProposals").document(uid).collection("items")
            .whereField("status", isEqualTo: "pending")
            .addSnapshotListener { snapshot, _ in
                onChange(snapshot?.documents.compactMap { try? $0.data(as: LimitProposal.self) } ?? [])
            }
    }

    func resolveProposal(forUid uid: String, proposalId: String, approve: Bool) async throws {
        try await db.collection("limitProposals").document(uid).collection("items").document(proposalId)
            .updateData(["status": approve ? "approved" : "rejected"])
    }

    // MARK: Unlock requests

    func createUnlockRequest(fromUid: String, toFriendUid: String, groupId: String, groupName: String, extraMinutes: Int) async throws {
        try await db.collection("unlockRequests").document(fromUid).collection("requests").addDocument(data: [
            "fromUid": fromUid,
            "toFriendUid": toFriendUid,
            "groupId": groupId,
            "groupName": groupName,
            "extraMinutes": extraMinutes,
            "status": "pending",
            "createdAt": FieldValue.serverTimestamp()
        ])
    }

    /// Requests I need to approve/deny, addressed to me across every friend's subcollection.
    func observeIncomingUnlockRequests(toFriendUid: String, onChange: @escaping ([UnlockRequest]) -> Void) -> ListenerRegistration {
        db.collectionGroup("requests")
            .whereField("toFriendUid", isEqualTo: toFriendUid)
            .whereField("status", isEqualTo: "pending")
            .addSnapshotListener { snapshot, _ in
                onChange(snapshot?.documents.compactMap { try? $0.data(as: UnlockRequest.self) } ?? [])
            }
    }

    /// My own requests a friend has approved but my device hasn't applied yet.
    func observeApprovedUnlockRequests(for uid: String, onChange: @escaping ([UnlockRequest]) -> Void) -> ListenerRegistration {
        db.collection("unlockRequests").document(uid).collection("requests")
            .whereField("status", isEqualTo: "approved")
            .addSnapshotListener { snapshot, _ in
                onChange(snapshot?.documents.compactMap { try? $0.data(as: UnlockRequest.self) } ?? [])
            }
    }

    func resolveUnlockRequest(fromUid: String, requestId: String, approve: Bool) async throws {
        try await db.collection("unlockRequests").document(fromUid).collection("requests").document(requestId)
            .updateData(["status": approve ? "approved" : "denied", "resolvedAt": FieldValue.serverTimestamp()])
    }

    /// Marks an approved request as applied, so the extra-time grant doesn't fire twice.
    func markUnlockRequestGranted(fromUid: String, requestId: String) async throws {
        try await db.collection("unlockRequests").document(fromUid).collection("requests").document(requestId)
            .updateData(["status": "granted"])
    }

    private static func dateString(daysAgo: Int) -> String {
        let date = Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date()) ?? Date()
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = .current
        return formatter.string(from: date)
    }
}
