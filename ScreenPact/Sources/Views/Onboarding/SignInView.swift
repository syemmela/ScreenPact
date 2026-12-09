import SwiftUI
import AuthenticationServices

struct SignInView: View {
    @ObservedObject var viewModel: AuthViewModel

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "person.2.badge.gearshape")
                .font(.system(size: 56))
            Text("ScreenPact")
                .font(.largeTitle.bold())
            Text("Hold each other accountable for phone usage.")
                .foregroundStyle(.secondary)

            SignInWithAppleButton(.signIn, onRequest: { request in
                viewModel.prepareSignInRequest(request)
            }, onCompletion: { result in
                viewModel.handleSignInCompletion(result)
            })
            .signInWithAppleButtonStyle(.black)
            .frame(height: 50)
            .padding(.horizontal, 40)

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage).foregroundStyle(.red).font(.footnote)
            }
        }
        .padding()
    }
}
