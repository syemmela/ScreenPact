import SwiftUI

struct AddFriendView: View {
    @ObservedObject var viewModel: FriendsViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Find a friend by username") {
                    TextField("username", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Search") {
                        Task { await viewModel.searchUsername(username) }
                    }
                    .disabled(username.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                if let result = viewModel.searchResult {
                    Section("Result") {
                        HStack {
                            Text(result.displayName)
                            Spacer()
                            Button("Add") {
                                Task {
                                    await viewModel.sendRequest(toUid: result.id ?? "")
                                    dismiss()
                                }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }

                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage).foregroundStyle(.red).font(.footnote)
                }
            }
            .navigationTitle("Add Friend")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}
