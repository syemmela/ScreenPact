import SwiftUI

struct TotalActivityView: View {
    struct AppUsage: Identifiable {
        let name: String
        let duration: TimeInterval
        var id: String { name }
    }

    struct Configuration {
        let totalDuration: TimeInterval
        let topApps: [AppUsage]
    }

    let configuration: Configuration

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(formatted(configuration.totalDuration))
                .font(.largeTitle.bold())
            ForEach(configuration.topApps) { app in
                HStack {
                    Text(app.name)
                    Spacer()
                    Text(formatted(app.duration)).foregroundStyle(.secondary)
                }
            }
        }
        .padding()
    }

    private func formatted(_ duration: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute]
        formatter.unitsStyle = .abbreviated
        return formatter.string(from: duration) ?? "0m"
    }
}
