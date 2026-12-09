import Foundation
import FirebaseFirestore

@MainActor
final class FriendsViewModel: ObservableObject {
    @Published private(set) var friendships: [Friendship] = []
    @Published private(set) var usersById: [String: AppUser] = [:]
    @Published var errorMessage: String?
    @Published var searchResult: AppUser?

    private let firestore = FirestoreService.shared
    private var listener: ListenerRegistration?
    let myUid: String

    init(myUid: String) {
        self.myUid = myUid
        listener = firestore.observeFriendships(for: myUid) { [weak self] friendships in
            Task { @MainActor in
                self?.friendships = friendships
                await self?.loadUsers(for: friendships)
            }
        }
    }

    deinit {
        listener?.remove()
    }

    var incomingRequests: [Friendship] {
        friendships.filter { $0.status == "pending" && $0.requestedBy != myUid }
    }

    var outgoingRequests: [Friendship] {
        friendships.filter { $0.status == "pending" && $0.requestedBy == myUid }
    }

    var acceptedFriends: [Friendship] {
        friendships.filter { $0.status == "accepted" }
    }

    var acceptedFriendUsers: [AppUser] {
        acceptedFriends.compactMap(user(for:))
    }

    func user(for friendship: Friendship) -> AppUser? {
        guard let otherUid = friendship.otherUid(than: myUid) else { return nil }
        return usersById[otherUid]
    }

    func searchUsername(_ username: String) async {
        searchResult = nil
        do {
            searchResult = try await firestore.findUser(byUsername: username)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func sendRequest(toUid: String) async {
        do {
            try await firestore.sendFriendRequest(from: myUid, toUid: toUid)
            searchResult = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func accept(_ friendship: Friendship) async {
        guard let id = friendship.id else { return }
        do {
            try await firestore.acceptFriendRequest(id: id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func remove(_ friendship: Friendship) async {
        guard let id = friendship.id else { return }
        do {
            try await firestore.removeFriendship(id: id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadUsers(for friendships: [Friendship]) async {
        let otherUids = Set(friendships.compactMap { $0.otherUid(than: myUid) })
        for uid in otherUids where usersById[uid] == nil {
            if let user = try? await firestore.fetchUser(uid: uid) {
                usersById[uid] = user
            }
        }
    }
}
