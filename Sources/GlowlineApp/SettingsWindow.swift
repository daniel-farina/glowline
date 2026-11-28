import AppKit
import GlowlineCore
import SwiftUI

struct SourceRow: Identifiable, Equatable {
    let name: String
    let builtIn: Bool
    let last: String
    let at: Date?
    var id: String { name }
}

final class SettingsModel: ObservableObject {
    weak var controller: Controller?
    private var loading = false

    @Published var set = RuleSet() {
        didSet {
            if !loading && set != oldValue { controller?.saveRules(set) }
        }
    }
    @Published var rows: [SourceRow] = []
    @Published var fileError: String?
    @Published var tab = "sources"
    @Published var selected: String?
    @Published var sample = "Sample message"
    @Published var testResult = ""
    @Published var thickness = 1
    @Published var reducedMotion = false
    @Published var followSystemMotion = true
    @Published var sittingEnabled = true
    @Published var calendarEnabled = false
    @Published var calendarNote = ""
    @Published var healthEnabled = false
    @Published var healthNote = ""

    func load(set: RuleSet, rows: [SourceRow], error: String?, settings: Settings, calendarNote: String, healthNote: String) {
        loading = true
        if self.set != set { self.set = set }
        if self.rows != rows { self.rows = rows }
        if fileError != error { fileError = error }
        if thickness != settings.thickness { thickness = settings.thickness }
        if reducedMotion != settings.reducedMotion { reducedMotion = settings.reducedMotion }
        if followSystemMotion != settings.followSystemMotion { followSystemMotion = settings.followSystemMotion }
        if sittingEnabled != settings.sittingEnabled { sittingEnabled = settings.sittingEnabled }
        if calendarEnabled != settings.calendarEnabled { calendarEnabled = settings.calendarEnabled }
        if self.calendarNote != calendarNote { self.calendarNote = calendarNote }
        if healthEnabled != settings.healthEnabled { healthEnabled = settings.healthEnabled }
        if self.healthNote != healthNote { self.healthNote = healthNote }
        if let s = selected, !set.rules.contains(where: { $0.id == s }) { selected = nil }
        loading = false
    }

    func enabled(_ row: SourceRow) -> Binding<Bool> {
        Binding(get: {
            switch row.name {
            case "sitting": return self.sittingEnabled
            case CalendarPill.source: return self.calendarEnabled
            case HealthStatus.source: return self.healthEnabled
            default: return self.set.sources[row.name]?.enabled ?? true
            }
        }, set: { on in
            switch row.name {
            case "sitting": self.controller?.setSitting(on)
            case CalendarPill.source: self.controller?.setCalendar(on)
            case HealthStatus.source: self.controller?.setHealth(on)
            default: self.prefs(row.name) { $0.enabled = on }
            }
        })
    }

    func zone(_ name: String) -> Binding<Zone?> {
        Binding(get: { self.set.sources[name]?.zone }, set: { z in self.prefs(name) { $0.zone = z } })
    }

    func prefs(_ name: String, _ change: (inout SourcePrefs) -> Void) {
        var p = set.sources[name] ?? SourcePrefs()
        change(&p)
        var s = set
        s.sources[name] = p.isDefault ? nil : p
        set = s
    }

    func detail(_ row: SourceRow) -> String {
        if row.name == CalendarPill.source { return calendarNote }
        if row.name == HealthStatus.source { return healthNote }
        if row.last.isEmpty { return row.name == "sitting" ? "Reminds you to move after a long stretch at the keyboard" : "Nothing received since Glowline started" }
        guard let at = row.at else { return row.last }
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return "\(row.last)  ·  \(f.string(from: at))"
    }

    var selection: Binding<Rule>? {
        guard let id = selected, set.rules.contains(where: { $0.id == id }) else { return nil }
        return Binding(get: {
            self.set.rules.first { $0.id == id } ?? Rule(id: id)
        }, set: { r in
            if let i = self.set.rules.firstIndex(where: { $0.id == id }) { self.set.rules[i] = r }
        })
    }

    func add() {
        let r = Rule(name: "New rule")
        set.rules.append(r)
        selected = r.id
        testResult = ""
    }

    func remove() {
        guard let i = set.rules.firstIndex(where: { $0.id == selected }) else { return }
        set.rules.remove(at: i)
        selected = set.rules.indices.contains(i) ? set.rules[i].id : set.rules.last?.id
    }

    func move(_ by: Int) {
        guard let i = set.rules.firstIndex(where: { $0.id == selected }) else { return }
        let j = i + by
        guard set.rules.indices.contains(j) else { return }
        set.rules.swapAt(i, j)
    }

    func choices(_ current: String) -> [String] {
        var names = rows.map(\.name)
        if current != "*" && !names.contains(current) { names.append(current) }
        return names
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        TabView(selection: $model.tab) {
            SourcesTab(model: model).tabItem { Label("Sources", systemImage: "dot.radiowaves.left.and.right") }.tag("sources")
            RulesTab(model: model).tabItem { Label("Rules", systemImage: "list.bullet.rectangle") }.tag("rules")
            QuietTab(model: model).tabItem { Label("Quiet hours", systemImage: "moon") }.tag("quiet")
            AppearanceTab(model: model).tabItem { Label("Appearance", systemImage: "paintbrush") }.tag("appearance")
        }
        .padding(16)
        .frame(width: 760, height: 540)
    }
}

struct FileErrorNote: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        if let e = model.fileError {
            VStack(alignment: .leading, spacing: 2) {
                Text("rules.json has a problem. The last good rules are still in use.").fontWeight(.medium)
                Text(e).font(.caption).textSelection(.enabled)
                Text("Changing a setting here rewrites the file and keeps the broken one as rules.json.bad.").font(.caption).foregroundStyle(.secondary)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.orange.opacity(0.15)))
        }
    }
}

struct SourcesTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Everything that has posted to the bar. Turn a source off to hide its pills and strip effects. Zone moves all of its pills to one place.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            FileErrorNote(model: model)
            List(model.rows) { row in
                HStack(spacing: 12) {
                    Toggle("", isOn: model.enabled(row)).labelsHidden().toggleStyle(.switch).controlSize(.small)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(row.name).fontWeight(.medium)
                            if row.builtIn { Text("Built in").font(.caption).foregroundStyle(.secondary) }
                        }
                        Text(model.detail(row)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Picker("Zone", selection: model.zone(row.name)) {
                        Text("As sent").tag(Zone?.none)
                        ForEach(Zone.allCases, id: \.self) { Text($0.rawValue.capitalized).tag(Zone?.some($0)) }
                    }
                    .labelsHidden()
                    .frame(width: 110)
                }
                .padding(.vertical, 3)
            }
        }
        .padding(.top, 8)
    }
}

struct RulesTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Rules are checked from top to bottom. The first one that matches a message decides what happens to it.")
                .foregroundStyle(.secondary)
            FileErrorNote(model: model)
            HStack(spacing: 12) {
                VStack(spacing: 6) {
                    List(selection: $model.selected) {
                        ForEach(model.set.rules) { r in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.name.isEmpty ? "Untitled rule" : r.name)
                                Text(r.summary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .opacity(r.enabled ? 1 : 0.45)
                            .padding(.vertical, 2)
                        }
                        .onMove { from, to in model.set.rules.move(fromOffsets: from, toOffset: to) }
                    }
                    HStack(spacing: 4) {
                        Button { model.add() } label: { Image(systemName: "plus") }.help("Add a rule")
                        Button { model.remove() } label: { Image(systemName: "minus") }.help("Delete the selected rule").disabled(model.selection == nil)
                        Button { model.move(-1) } label: { Image(systemName: "arrow.up") }.help("Move up").disabled(model.selection == nil)
                        Button { model.move(1) } label: { Image(systemName: "arrow.down") }.help("Move down").disabled(model.selection == nil)
                        Spacer()
                    }
                }
                .frame(width: 280)
                if let rule = model.selection {
                    RuleEditor(rule: rule, model: model)
                } else {
                    Text(model.set.rules.isEmpty ? "No rules yet. Everything shows as sent.\nAdd one with the plus button." : "Select a rule to edit it.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .padding(.top, 8)
    }
}

struct RuleEditor: View {
    @Binding var rule: Rule
    @ObservedObject var model: SettingsModel

    func text(_ b: Binding<String?>) -> Binding<String> {
        Binding(get: { b.wrappedValue ?? "" }, set: { b.wrappedValue = $0.isEmpty ? nil : $0 })
    }

    func number(_ b: Binding<Double?>) -> Binding<String> {
        Binding(get: {
            guard let v = b.wrappedValue else { return "" }
            return v == v.rounded() ? String(Int(v)) : String(v)
        }, set: { s in
            b.wrappedValue = Double(s.trimmingCharacters(in: .whitespaces)).flatMap { $0 >= 0 ? $0 : nil }
        })
    }

    var badRegex: Bool {
        guard let x = rule.regex, !x.isEmpty else { return false }
        return (try? NSRegularExpression(pattern: x)) == nil
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $rule.name)
                Toggle("Enabled", isOn: $rule.enabled)
            }
            Section("When a message") {
                Picker("Comes from", selection: $rule.source) {
                    Text("Any source").tag("*")
                    ForEach(model.choices(rule.source), id: \.self) { Text($0).tag($0) }
                }
                Picker("Has kind", selection: $rule.kind) {
                    Text("Any").tag(Kind?.none)
                    ForEach(Kind.allCases, id: \.self) { Text($0.rawValue).tag(Kind?.some($0)) }
                }
                TextField("Text contains", text: text($rule.contains))
                TextField("Text matches regex", text: text($rule.regex))
                if badRegex { Text("This is not a valid regular expression, so the rule is not saved until it is fixed.").font(.caption).foregroundStyle(.orange) }
            }
            Section("Then") {
                Picker("Do", selection: $rule.action) {
                    Text("Show as sent").tag(RuleAction.show)
                    Text("Mute").tag(RuleAction.mute)
                    Text("Restyle").tag(RuleAction.restyle)
                    Text("Escalate with a strip effect").tag(RuleAction.escalate)
                    Text("Quiet: pill only, no strip effect").tag(RuleAction.quiet)
                }
                if rule.restyles {
                    Picker("Show as kind", selection: $rule.setKind) {
                        Text("As sent").tag(Kind?.none)
                        ForEach(Kind.allCases, id: \.self) { Text($0.rawValue).tag(Kind?.some($0)) }
                    }
                    Picker("In zone", selection: $rule.setZone) {
                        Text("As sent").tag(Zone?.none)
                        ForEach(Zone.allCases, id: \.self) { Text($0.rawValue.capitalized).tag(Zone?.some($0)) }
                    }
                    TextField("Seconds on screen", text: number($rule.setTtl), prompt: Text("as sent, 0 = until removed"))
                }
                if rule.action == .escalate {
                    Picker("Strip effect", selection: Binding(get: { rule.effect ?? .needs }, set: { rule.effect = $0 })) {
                        ForEach(Effect.allCases.filter { $0 != .idle }.reversed(), id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    TextField("For seconds", text: number($rule.seconds), prompt: Text("10"))
                }
            }
            Section("Try it") {
                TextField("Sample text", text: $model.sample)
                HStack {
                    Button("Test") { model.testResult = model.controller?.test(rule, sample: model.sample) ?? "" }
                    Text(model.testResult).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: rule.id) { _ in model.testResult = "" }
    }
}

struct QuietTab: View {
    @ObservedObject var model: SettingsModel

    func time(_ path: WritableKeyPath<QuietHours, String>) -> Binding<Date> {
        Binding(get: {
            let m = QuietHours.minutes(model.set.quietHours[keyPath: path]) ?? 0
            return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
        }, set: { d in
            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
            model.set.quietHours[keyPath: path] = QuietHours.text((c.hour ?? 0) * 60 + (c.minute ?? 0))
        })
    }

    var body: some View {
        Form {
            Section {
                Toggle("Quiet hours", isOn: $model.set.quietHours.enabled)
                DatePicker("From", selection: time(\.start), displayedComponents: .hourAndMinute).disabled(!model.set.quietHours.enabled)
                DatePicker("Until", selection: time(\.end), displayedComponents: .hourAndMinute).disabled(!model.set.quietHours.enabled)
            } footer: {
                Text("During quiet hours pills still appear, but the strip stays dark unless something is critical.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .formStyle(.grouped)
    }
}

struct AppearanceTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section("Strip") {
                Picker("Thickness", selection: Binding(get: { model.thickness }, set: { model.controller?.setThickness(to: $0) })) {
                    Text("1").tag(1)
                    Text("2").tag(2)
                }
                .pickerStyle(.segmented)
            }
            Section("Motion") {
                Toggle("Reduced motion", isOn: Binding(get: { model.reducedMotion }, set: { model.controller?.setReduced($0) }))
                Toggle("Follow system Reduce Motion", isOn: Binding(get: { model.followSystemMotion }, set: { model.controller?.setFollow($0) }))
            }
            Section("Rules file") {
                Text(Paths.rules).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: Paths.rules)]) }
            }
        }
        .formStyle(.grouped)
    }
}

final class SettingsWindow {
    private var window: NSWindow?

    var visible: Bool { window?.isVisible ?? false }

    func show(_ model: SettingsModel) {
        if window == nil {
            let w = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model)))
            w.title = "Glowline Settings"
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
