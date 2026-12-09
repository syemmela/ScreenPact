import SwiftUI

struct UsernamePickerView: View {
    @ObservedObject var viewModel: AuthViewModel
    @State private var username = ""
    @State private var isSaving = false

    var body: some View {
        VStack(spacing: 20) {
            Text("Choose a username")
                .font(.title2.bold())
            Text("Friends will use this to add you.")
                .foregroundStyle(.secondary)

            TextField("username", text: $username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 40)

            Button("Continue") {
                Task {
                    isSaving = true
                    await viewModel.claimUsername(username)
                    isSaving = false
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(username.trimmingCharacters(in: .whitespaces).isEmpty || isSaving)

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage).foregroundStyle(.red).font(.footnote)
            }
        }
        .padding()
    }
}
