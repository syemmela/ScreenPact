import SwiftUI

struct FriendDetailView: View {
    let friendUid: String
    let displayName: String
    @StateObject private var viewModel: FriendProgressViewModel
    @State private var changingLimitFor: FriendProgressViewModel.Row?

    init(myUid: String, friendUid: String, displayName: String) {
        self.friendUid = friendUid
        self.displayName = displayName
        _viewModel = StateObject(wrappedValue: FriendProgressViewModel(myUid: myUid, friendUid: friendUid))
    }

    var body: some View {
        List {
            if viewModel.streak > 0 {
                Section {
                    HStack {
                        Image(systemName: "flame.fill").foregroundStyle(.orange)
                        Text("\(viewModel.streak) day streak")
                    }
                }
            }

            Section("Today's progress") {
                if viewModel.rows.isEmpty {
                    Text("No groups shared yet.").foregroundStyle(.secondary)
                }
                ForEach(viewModel.rows) { row in
                    Button {
                        if viewModel.myPermissionOverFriend != .view {
                            changingLimitFor = row
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(row.name).font(.headline)
                            Text("\(row.step)+ min / \(row.limitMinutes) min limit\(row.limitHit ? " — limit hit" : "")")
                                .font(.subheadline)
                                .foregroundStyle(row.limitHit ? .red : .secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(viewModel.myPermissionOverFriend == .view ? .primary : Color.accentColor)
                }
            }

            Section("What \(displayName) can do to your limits") {
                Picker("Permission", selection: Binding(
                    get: { viewModel.friendsPermissionOverMe },
                    set: { level in Task { await viewModel.setFriendsPermissionOverMe(level) } }
                )) {
                    Text("View only").tag(PermissionLevel.view)
                    Text("Can suggest limits").tag(PermissionLevel.suggest)
                    Text("Can set limits").tag(PermissionLevel.set)
                }
                .pickerStyle(.segmented)
            }
        }
        .navigationTitle(displayName)
        .sheet(item: $changingLimitFor) { row in
            ChangeLimitSheet(row: row, permission: viewModel.myPermissionOverFriend) { minutes in
                Task { await viewModel.changeLimit(groupId: row.id, groupName: row.name, minutes: minutes) }
            }
        }
    }
}

private struct ChangeLimitSheet: View {
    let row: FriendProgressViewModel.Row
    let permission: PermissionLevel
    let onSubmit: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var minutes: Int

    init(row: FriendProgressViewModel.Row, permission: PermissionLevel, onSubmit: @escaping (Int) -> Void) {
        self.row = row
        self.permission = permission
        self.onSubmit = onSubmit
        _minutes = State(initialValue: row.limitMinutes)
    }

    var body: some View {
        NavigationStack {
            Form {
                Stepper("\(minutes) minutes", value: $minutes, in: 15...480, step: 15)
                Text(permission == .set
                     ? "This applies immediately."
                     : "This will be suggested to \(row.name) — they approve it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .navigationTitle("\(row.name) limit")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(permission == .set ? "Set" : "Suggest") {
                        onSubmit(minutes)
                        dismiss()
                    }
                }
            }
        }
    }
}
