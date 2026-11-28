import GlowlineHealthKit
import SwiftUI

struct ShareView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            ForEach(MetricGroup.allCases, id: \.self) { group in
                Section {
                    ForEach(HealthMetric.allCases.filter { $0.group == group }, id: \.self) { metric in
                        Toggle(isOn: binding(metric)) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(metric.title)
                                    Text(metric.detail)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: metric.symbol)
                            }
                        }
                    }
                } header: {
                    Text(group.title)
                } footer: {
                    if group == .phone {
                        Text("iOS does not wake apps when the battery changes. The level is sent when Health wakes this app, when you open it, or when a Shortcuts automation runs Sync Glowline.")
                    }
                }
            }
            HistorySection()
            Section {
                Text("Turning a kind of data on makes iOS ask for it once. What is off is neither read nor sent, and it is removed from your iCloud record at the next sync. Your Mac decides which of the shared values it shows.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("What to share")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func binding(_ metric: HealthMetric) -> Binding<Bool> {
        Binding(
            get: { model.share.has(metric) },
            set: { on in Task { await model.setShared(metric, on) } }
        )
    }
}
