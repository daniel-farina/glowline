import GlowlineHealthKit
import SwiftUI

struct DashboardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.locale) private var locale
    @Environment(\.openURL) private var openURL
    @State private var askAmount = false
    @State private var amount = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Today") {
                    if let s = model.snapshot {
                        let readings = HealthReadings.all(for: s, locale: locale)
                        ForEach(readings, id: \.id) { reading in
                            row(symbol(reading), title(reading), value(reading))
                        }
                        if readings.isEmpty {
                            Text("Nothing is shared. Choose what to share below.")
                                .foregroundStyle(.secondary)
                        }
                        if s.shares(.steps), let moved = s.lastMovementAt {
                            row("clock.arrow.circlepath", "Last movement", moved.formatted(date: .omitted, time: .shortened))
                        }
                    } else {
                        Text(model.syncing ? "Reading Health..." : "No numbers yet.")
                            .foregroundStyle(.secondary)
                    }
                }
                if model.health == .noData {
                    let earlyDay = Calendar.current.component(.hour, from: Date()) < 6
                    Section {
                        if earlyDay {
                            Label("New day, nothing recorded yet", systemImage: "moon.stars")
                                .foregroundStyle(.secondary)
                        } else {
                            Label("No activity found for today", systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                        }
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
                Section {
                    HStack(spacing: 12) {
                        ForEach(WaterChoice.standard(locale), id: \.milliliters) { choice in
                            Button(choice.title) {
                                Task { _ = await model.log(milliliters: choice.milliliters) }
                            }
                            .buttonStyle(.bordered)
                        }
                        Button("Other") { askAmount = true }
                            .buttonStyle(.bordered)
                        Spacer()
                        if model.waterBusy { ProgressView() }
                    }
                    if let note = model.waterNote {
                        Text(note)
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                } header: {
                    Text("Log water")
                } footer: {
                    Text("Saved to Health. The first tap makes iOS ask for permission to write water.")
                }
                Section {
                    NavigationLink {
                        ShareView()
                    } label: {
                        Label("What to share", systemImage: "slider.horizontal.3")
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
                Section("Shortcuts") {
                    Text("The Shortcuts app has a Send to Glowline action. Use it in an automation, such as arriving home or a timer ending, to put a short message on your Mac's bar. It reaches the Mac within a few minutes.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section {
                    Text("In the background iOS updates these numbers about once an hour. They are saved only to your private iCloud storage.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Glowline")
            .refreshable { await model.sync() }
            .alert("Log water", isPresented: $askAmount) {
                TextField(WaterChoice.unit(locale), text: $amount)
                    .keyboardType(.decimalPad)
                Button("Log") {
                    let ml = WaterChoice.milliliters(amount, locale: locale)
                    amount = ""
                    if let ml { Task { _ = await model.log(milliliters: ml) } }
                }
                Button("Cancel", role: .cancel) { amount = "" }
            } message: {
                Text("Amount in \(WaterChoice.unit(locale))")
            }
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

    private func metric(_ reading: HealthReading) -> HealthMetric? {
        HealthMetric(rawValue: reading.id)
    }

    private func symbol(_ reading: HealthReading) -> String {
        metric(reading)?.symbol ?? "circle"
    }

    private func title(_ reading: HealthReading) -> String {
        metric(reading)?.title ?? reading.label.capitalized
    }

    private func value(_ reading: HealthReading) -> String {
        switch reading.unit {
        case "steps", "hours", "flights", "workouts":
            return reading.text
        case "%":
            let s = model.snapshot
            if s?.charging == true { return "\(reading.text), charging" }
            if s?.lowPower == true { return "\(reading.text), Low Power Mode" }
            return reading.text
        case "min":
            return reading.id == HealthMetric.sleep.rawValue ? reading.text.lowercased() : "\(reading.text) min"
        default:
            return "\(reading.text) \(reading.unit)"
        }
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

struct WaterChoice {
    let title: String
    let milliliters: Double

    static func us(_ locale: Locale) -> Bool {
        locale.measurementSystem == .us
    }

    static func unit(_ locale: Locale) -> String {
        us(locale) ? "fl oz" : "ml"
    }

    static func standard(_ locale: Locale) -> [WaterChoice] {
        let amounts: [Double] = us(locale) ? [8 / WaterMath.ouncesPerMilliliter, 16 / WaterMath.ouncesPerMilliliter] : [250, 500]
        return amounts.map { WaterChoice(title: WaterMath.amount(milliliters: $0, locale: locale), milliliters: $0) }
    }

    static func milliliters(_ text: String, locale: Locale) -> Double? {
        let clean = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let n = Double(clean), n > 0 else { return nil }
        let ml = us(locale) ? n / WaterMath.ouncesPerMilliliter : n
        return ml <= IntakeEntry.maxMilliliters ? ml : nil
    }
}
