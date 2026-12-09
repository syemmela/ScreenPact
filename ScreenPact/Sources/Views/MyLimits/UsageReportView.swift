import SwiftUI
import DeviceActivity

struct UsageReportView: View {
    private let filter = DeviceActivityFilter(
        segment: .daily(during: Calendar.current.dateInterval(of: .day, for: .now) ?? DateInterval(start: .now, duration: 0)),
        users: .all,
        devices: .init([.iPhone, .iPad])
    )

    var body: some View {
        #if targetEnvironment(simulator)
        VStack(spacing: 12) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 40))
            Text("Usage charts require a real device — DeviceActivityReport doesn't render in the Simulator.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .padding()
        .navigationTitle("My Usage")
        #else
        DeviceActivityReport(.totalActivity, filter: filter)
            .navigationTitle("My Usage")
        #endif
    }
}
