import Foundation
import AuthenticationServices
import CryptoKit
import FirebaseAuth
import FirebaseMessaging

@MainActor
final class AuthViewModel: ObservableObject {
    @Published private(set) var currentUser: AppUser?
    @Published var needsUsername = false
    @Published var errorMessage: String?

    private let firestore = FirestoreService.shared
    private var currentNonce: String?
    private var pendingDisplayName: String?

    var uid: String? { Auth.auth().currentUser?.uid }

    init() {
        if Auth.auth().currentUser != nil {
            Task { await loadCurrentUser() }
        }
    }

    func prepareSignInRequest(_ request: ASAuthorizationAppleIDRequest) {
        let nonce = Self.randomNonceString()
        currentNonce = nonce
        request.requestedScopes = [.fullName]
        request.nonce = Self.sha256(nonce)
    }

    func handleSignInCompletion(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            errorMessage = error.localizedDescription
        case .success(let authorization):
            Task { await signInToFirebase(with: authorization) }
        }
    }

    private func signInToFirebase(with authorization: ASAuthorization) async {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let nonce = currentNonce,
              let tokenData = credential.identityToken,
              let idToken = String(data: tokenData, encoding: .utf8) else {
            errorMessage = "Apple sign-in did not return a valid credential."
            return
        }
        pendingDisplayName = [credential.fullName?.givenName, credential.fullName?.familyName]
            .compactMap { $0 }
            .joined(separator: " ")

        let firebaseCredential = OAuthProvider.credential(providerID: .apple, idToken: idToken, rawNonce: nonce)
        do {
            try await Auth.auth().signIn(with: firebaseCredential)
            await loadCurrentUser()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadCurrentUser() async {
        guard let uid else { return }
        do {
            if let user = try await firestore.fetchUser(uid: uid) {
                currentUser = user
                needsUsername = false
                if let token = try? await Messaging.messaging().token() {
                    try? await firestore.registerFCMToken(uid: uid, token: token)
                }
            } else {
                needsUsername = true
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func claimUsername(_ username: String) async {
        guard let uid else { return }
        let displayName = pendingDisplayName?.isEmpty == false ? pendingDisplayName! : username
        do {
            try await firestore.createUser(uid: uid, username: username, displayName: displayName)
            await loadCurrentUser()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signOut() {
        try? Auth.auth().signOut()
        currentUser = nil
        needsUsername = false
    }

    // Apple's recommended nonce helpers for Sign in with Apple + Firebase.
    private static func randomNonceString(length: Int = 32) -> String {
        let charset: [Character] = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remaining = length
        while remaining > 0 {
            var randoms = [UInt8](repeating: 0, count: 16)
            _ = SecRandomCopyBytes(kSecRandomDefault, randoms.count, &randoms)
            for random in randoms where remaining > 0 {
                if random < charset.count {
                    result.append(charset[Int(random)])
                    remaining -= 1
                }
            }
        }
        return result
    }

    private static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
