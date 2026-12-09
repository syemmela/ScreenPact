import SwiftUI

struct FriendsView: View {
    @ObservedObject var viewModel: FriendsViewModel
    @State private var isAddingFriend = false

    var body: some View {
        NavigationStack {
            List {
                if !viewModel.incomingRequests.isEmpty {
                    Section("Requests") {
                        ForEach(viewModel.incomingRequests) { friendship in
                            IncomingRequestRow(
                                name: viewModel.user(for: friendship)?.displayName ?? "Someone",
                                onAccept: { Task { await viewModel.accept(friendship) } },
                                onDecline: { Task { await viewModel.remove(friendship) } }
                            )
                        }
                    }
                }

                if !viewModel.outgoingRequests.isEmpty {
                    Section("Pending") {
                        ForEach(viewModel.outgoingRequests) { friendship in
                            Text(viewModel.user(for: friendship)?.displayName ?? "Someone")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Friends") {
                    if viewModel.acceptedFriends.isEmpty {
                        Text("No friends yet — add one below.").foregroundStyle(.secondary)
                    }
                    ForEach(viewModel.acceptedFriends) { friendship in
                        if let user = viewModel.user(for: friendship) {
                            NavigationLink(user.displayName) {
                                FriendDetailView(myUid: viewModel.myUid, friendUid: user.id ?? "", displayName: user.displayName)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Friends")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: { isAddingFriend = true }) {
                        Image(systemName: "person.badge.plus")
                    }
                }
            }
            .sheet(isPresented: $isAddingFriend) {
                AddFriendView(viewModel: viewModel)
            }
        }
    }
}

private struct IncomingRequestRow: View {
    let name: String
    let onAccept: () -> Void
    let onDecline: () -> Void

    var body: some View {
        HStack {
            Text(name)
            Spacer()
            Button("Accept", action: onAccept).buttonStyle(.borderedProminent)
            Button("Decline", action: onDecline).buttonStyle(.bordered)
        }
    }
}
