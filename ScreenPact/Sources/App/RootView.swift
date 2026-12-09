import SwiftUI

struct RootView: View {
    @StateObject private var authViewModel = AuthViewModel()

    var body: some View {
        Group {
            if let uid = authViewModel.uid, authViewModel.currentUser != nil {
                SignedInView(uid: uid)
            } else if authViewModel.needsUsername {
                UsernamePickerView(viewModel: authViewModel)
            } else {
                SignInView(viewModel: authViewModel)
            }
        }
    }
}

private struct SignedInView: View {
    let uid: String
    @StateObject private var limitsViewModel: LimitsViewModel
    @StateObject private var friendsViewModel: FriendsViewModel
    @StateObject private var unlockRequestsViewModel: UnlockRequestsViewModel
    @Environment(\.scenePhase) private var scenePhase

    init(uid: String) {
        self.uid = uid
        _limitsViewModel = StateObject(wrappedValue: LimitsViewModel(uid: uid))
        _friendsViewModel = StateObject(wrappedValue: FriendsViewModel(myUid: uid))
        _unlockRequestsViewModel = StateObject(wrappedValue: UnlockRequestsViewModel(myUid: uid))
    }

    var body: some View {
        TabView {
            Group {
                if limitsViewModel.authorizationStatus == .approved {
                    MyLimitsView(viewModel: limitsViewModel)
                } else {
                    AuthorizationView(viewModel: limitsViewModel)
                }
            }
            .tabItem { Label("My Limits", systemImage: "hourglass") }

            FriendsView(viewModel: friendsViewModel)
                .tabItem { Label("Friends", systemImage: "person.2") }

            UnlockRequestsView(viewModel: unlockRequestsViewModel, friends: friendsViewModel.acceptedFriendUsers)
                .tabItem { Label("Requests", systemImage: "bell") }
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active {
                Task { await limitsViewModel.syncNow() }
                limitsViewModel.healScheduleToPersistedLimits()
                unlockRequestsViewModel.refreshDrafts()
            }
        }
        .task {
            await limitsViewModel.syncNow()
        }
    }
}
