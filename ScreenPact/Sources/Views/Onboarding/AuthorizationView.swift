import SwiftUI

struct AuthorizationView: View {
    @ObservedObject var viewModel: LimitsViewModel

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "hourglass")
                .font(.system(size: 56))
            Text("ScreenPact needs Screen Time access")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text("This lets ScreenPact track your app usage and apply limits you and your friends agree on.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            if viewModel.authorizationStatus == .denied {
                Text("Access was denied. Enable it in Settings > Screen Time > ScreenPact.")
                    .foregroundStyle(.red)
                    .font(.footnote)
            }

            Button("Allow Screen Time Access") {
                Task { await viewModel.requestAuthorization() }
            }
            .buttonStyle(.borderedProminent)

            #if targetEnvironment(simulator)
            Text("Running in Simulator mock mode — authorization is simulated.")
                .font(.caption)
                .foregroundStyle(.orange)
            #endif
        }
        .padding()
    }
}
