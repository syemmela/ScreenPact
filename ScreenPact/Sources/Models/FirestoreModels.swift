import Foundation
import FirebaseFirestore

struct AppUser: Codable, Identifiable, Equatable {
    @DocumentID var id: String?
    var username: String
    var displayName: String
    var createdAt: Date
    var fcmTokens: [String]?
}

/// Doc id is the sorted pair "<uidA>_<uidB>" so a relationship has exactly one row,
/// no duplicate mutual rows to keep in sync.
struct Friendship: Codable, Identifiable, Equatable {
    @DocumentID var id: String?
    var uids: [String]
    var status: String // "pending" | "accepted"
    var requestedBy: String
    var createdAt: Date
    var acceptedAt: Date?

    static func documentId(_ uidA: String, _ uidB: String) -> String {
        [uidA, uidB].sorted().joined(separator: "_")
    }

    func otherUid(than uid: String) -> String? {
        uids.first { $0 != uid }
    }
}

/// Mirrors a TrackedGroup's metadata (never the app/category tokens — those stay device-local).
/// Lets friends see group names/limits and, in a later stage, set them.
struct RemoteGroup: Codable, Identifiable, Equatable {
    @DocumentID var id: String?
    var name: String
    var dailyLimitMinutes: Int
    var colorHex: String
}

struct RemoteGroupProgress: Codable, Equatable {
    var name: String
    var step: Int
    var limitHit: Bool
    var limitMinutes: Int
}

struct DailyProgress: Codable, Equatable {
    var groups: [String: RemoteGroupProgress]
    var streak: Int
    var date: String
}

enum PermissionLevel: String, Codable {
    case view
    case suggest
    case set
}

/// A friend's suggested limit change on an existing group, awaiting the owner's approval.
/// Only created when the friend's permission level is `.suggest` — `.set` writes the group directly.
struct LimitProposal: Codable, Identifiable, Equatable {
    @DocumentID var id: String?
    var fromUid: String
    var groupId: String
    var groupName: String
    var dailyLimitMinutes: Int
    var status: String // "pending" | "approved" | "rejected"
}

/// Lives under unlockRequests/{fromUid}/requests/{id} — fromUid is whoever is blocked and asking.
/// Status moves pending -> approved|denied (friend's decision) -> granted (fromUid's device applied it).
struct UnlockRequest: Codable, Identifiable, Equatable {
    @DocumentID var id: String?
    var fromUid: String
    var toFriendUid: String
    var groupId: String
    var groupName: String
    var extraMinutes: Int
    var status: String
}
