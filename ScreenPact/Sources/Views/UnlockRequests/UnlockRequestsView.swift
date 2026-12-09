import SwiftUI

struct UnlockRequestsView: View {
    @ObservedObject var viewModel: UnlockRequestsViewModel
    let friends: [AppUser]
    @State private var sendingDraft: UnlockRequestDraft?

    var body: some View {
        NavigationStack {
            List {
                if !viewModel.pendingDrafts.isEmpty {
                    Section("Ask a friend for more time") {
                        ForEach(viewModel.pendingDrafts) { draft in
                            Button {
                                sendingDraft = draft
                            } label: {
                                HStack {
                                    VStack(alignment: .leading) {
                                        Text(draft.groupName).font(.headline)
                                        Text("+\(draft.extraMinutes) min").font(.subheadline).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text("Send").foregroundStyle(Color.accentColor)
                                }
                            }
                            .buttonStyle(.plain)
                            .swipeActions {
                                Button("Dismiss", role: .destructive) { viewModel.dismissDraft(draft) }
                            }
                        }
                    }
                }

                Section("Incoming requests") {
                    if viewModel.incomingRequests.isEmpty {
                        Text("No pending requests.").foregroundStyle(.secondary)
                    }
                    ForEach(viewModel.incomingRequests) { request in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(viewModel.requesterNames[request.fromUid] ?? "A friend") wants +\(request.extraMinutes) min")
                                .font(.headline)
                            Text(request.groupName).font(.subheadline).foregroundStyle(.secondary)
                            HStack {
                                Button("Approve") { Task { await viewModel.approve(request) } }
                                    .buttonStyle(.borderedProminent)
                                Button("Deny") { Task { await viewModel.deny(request) } }
                                    .buttonStyle(.bordered)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Requests")
            .sheet(item: $sendingDraft) { draft in
                FriendPickerSheet(draft: draft, friends: friends) { friendUid in
                    Task { await viewModel.send(draft, toFriendUid: friendUid) }
                }
            }
        }
    }
}

private struct FriendPickerSheet: View {
    let draft: UnlockRequestDraft
    let friends: [AppUser]
    let onPick: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(friends) { friend in
                Button(friend.displayName) {
                    onPick(friend.id ?? "")
                    dismiss()
                }
            }
            .navigationTitle("Ask who?")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
