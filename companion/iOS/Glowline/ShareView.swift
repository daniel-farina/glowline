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
                Toggle(isOn: Binding(get: { model.logWater }, set: { on in Task { await model.setLogWater(on) } })) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Log water from the Mac")
                            Text("Water you log on your Mac's bar is written to Health by this iPhone.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "drop.circle")
                    }
                }
                if let note = model.waterNote {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            } header: {
                Text("From your Mac")
            } footer: {
                Text("This is the only thing Glowline writes to Health. iOS asks for permission once. Entries usually arrive within a minute, and at the latest the next time this app runs.")
            }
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
