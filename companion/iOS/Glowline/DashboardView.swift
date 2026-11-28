import GlowlineHealthKit
import SwiftUI

struct DashboardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.locale) private var locale
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            List {
                Section("Today") {
                    if let s = model.snapshot {
                        row("figure.walk", "Steps", PillFormat.whole(s.steps, locale: locale))
                        row("flame", "Active energy", "\(PillFormat.whole(Int(s.activeEnergyKcal.rounded()), locale: locale)) kcal")
                        row("map", "Distance", distance(s))
                        row("figure.stand", "Stand hours", PillFormat.whole(s.standHours, locale: locale))
                        row("timer", "Exercise", "\(PillFormat.whole(s.exerciseMinutes, locale: locale)) min")
                        if let moved = s.lastMovementAt {
                            row("clock.arrow.circlepath", "Last movement", moved.formatted(date: .omitted, time: .shortened))
                        }
                    } else {
                        Text(model.syncing ? "Reading Health..." : "No numbers yet.")
                            .foregroundStyle(.secondary)
                    }
                }
                if model.health == .noData {
                    Section {
                        Label("No activity found for today", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                        Text("If the day has only started, this is normal. If you declined access, iOS does not tell apps, so the numbers stay at zero. Turn the categories on in Settings, under Health, Data Access and Devices, Glowline.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                }
                if model.health == .unavailable {
                    Section {
                        Label("Health data is not available on this device.", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                }
                Section("Sync") {
                    row("icloud", "iCloud", cloudText)
                    row("arrow.triangle.2.circlepath", "Last sync", model.lastSync.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Never")
                    if !model.configured {
                        Text("This build has no iCloud container. Fill in Local.xcconfig and build again.")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    } else if model.cloud == .signedOut {
                        Text("Sign in to iCloud in Settings and turn on iCloud Drive so the numbers can reach your Mac.")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    } else if model.cloud == .restricted {
                        Text("iCloud is restricted on this device, so nothing can be saved.")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                    if let problem = model.problem {
                        Text(problem)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    Button {
                        Task { await model.sync() }
                    } label: {
                        HStack {
                            Text(model.syncing ? "Syncing..." : "Sync now")
                            Spacer()
                            if model.syncing { ProgressView() }
                        }
                    }
                    .disabled(model.syncing)
                }
                Section {
                    Text("In the background iOS updates these numbers about once an hour. They are saved only to your private iCloud storage.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Glowline")
            .refreshable { await model.sync() }
        }
    }

    private var cloudText: String {
        switch model.cloud {
        case .available: return "Signed in"
        case .signedOut: return "Not signed in"
        case .restricted: return "Restricted"
        case .unknown: return "Checking"
        }
    }

    private func distance(_ s: HealthSnapshot) -> String {
        let unit = DistanceUnit(locale: locale)
        return "\(PillFormat.oneDecimal(unit.value(meters: s.distanceMeters), locale: locale)) \(unit.label.lowercased())"
    }

    private func row(_ icon: String, _ title: String, _ value: String) -> some View {
        HStack {
            Label(title, systemImage: icon)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}
