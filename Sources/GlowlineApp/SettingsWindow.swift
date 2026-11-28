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
    @Published var focusPill: String?
    @Published var clickable = true
    @Published var iconSet = IconSet.symbols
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
    @Published var pluginsEnabled = false
    @Published var pluginsNote = ""
    @Published var pills: [PillRow] = []
    @Published var readingOn: [String: Bool] = [:]
    @Published var readingTitles: [String: String] = [:]
    @Published var clockZones = ""
    @Published var clockTwelveHour = false
    @Published var weatherCity = ""
    @Published var weatherFahrenheit = false
    @Published var optionsNote = ""

    func loadOptions(_ d: UserDefaults) {
        let zones = (d.stringArray(forKey: ClockSource.zonesKey) ?? []).joined(separator: ", ")
        if clockZones != zones { clockZones = zones }
        let twelve = d.bool(forKey: ClockSource.twelveHourKey)
        if clockTwelveHour != twelve { clockTwelveHour = twelve }
        let city = d.string(forKey: WeatherSource.cityKey) ?? ""
        if weatherCity != city { weatherCity = city }
        let f = d.bool(forKey: WeatherSource.fahrenheitKey)
        if weatherFahrenheit != f { weatherFahrenheit = f }
    }

    func apply(_ key: Control.Key, _ value: Any?) {
        var o: [String: Any] = ["op": "config", "key": key.rawValue]
        o["value"] = value ?? NSNull()
        do {
            guard case let .config(k, v)? = try Control.parse(encode(o)) else { return }
            optionsNote = ""
            controller?.setConfig(k, v)
        } catch {
            optionsNote = "\(error)"
        }
    }

    func applyZones(_ text: String) {
        let list = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        apply(.clockZones, list.isEmpty ? nil : list)
    }

    func load(set: RuleSet, rows: [SourceRow], error: String?, settings: Settings, calendarNote: String, healthNote: String,
              pluginsNote: String, pills: [PillRow], readingOn: [String: Bool], readingTitles: [String: String]) {
        loading = true
        if self.pills != pills { self.pills = pills }
        if self.readingOn != readingOn { self.readingOn = readingOn }
        if self.readingTitles != readingTitles { self.readingTitles = readingTitles }
        if self.set != set { self.set = set }
        if self.rows != rows { self.rows = rows }
        if fileError != error { fileError = error }
        if thickness != settings.thickness { thickness = settings.thickness }
        if reducedMotion != settings.reducedMotion { reducedMotion = settings.reducedMotion }
        if followSystemMotion != settings.followSystemMotion { followSystemMotion = settings.followSystemMotion }
        if clickable != settings.clickable { clickable = settings.clickable }
        if iconSet != IconPrefs.set { iconSet = IconPrefs.set }
        if sittingEnabled != settings.sittingEnabled { sittingEnabled = settings.sittingEnabled }
        if calendarEnabled != settings.calendarEnabled { calendarEnabled = settings.calendarEnabled }
        if self.calendarNote != calendarNote { self.calendarNote = calendarNote }
        if healthEnabled != settings.healthEnabled { healthEnabled = settings.healthEnabled }
        if self.healthNote != healthNote { self.healthNote = healthNote }
        if pluginsEnabled != settings.pluginsEnabled { pluginsEnabled = settings.pluginsEnabled }
        if self.pluginsNote != pluginsNote { self.pluginsNote = pluginsNote }
        loadOptions(settings.d)
        if let s = selected, !set.rules.contains(where: { $0.id == s }) { selected = nil }
        loading = false
    }

    var anyHidden: Bool {
        self.set.pills.contains { !$0.enabled || $0.mutedUntil != nil } || self.set.sources.values.contains { !$0.enabled }
    }

    var hiddenNote: String {
        let off = self.set.pills.filter { !$0.enabled }.count
        let muted = self.set.pills.filter { $0.muted(at: Date()) }.count
        if off == 0 && muted == 0 { return "Nothing is hidden. Right click a pill on the bar to hide, mute or move it." }
        return "\(off) hidden, \(muted) muted for now. Hidden pills stay in this list with their switch off."
    }

    func enabled(_ row: SourceRow) -> Binding<Bool> {
        Binding(get: {
            switch row.name {
            case "sitting": return self.sittingEnabled
            case CalendarPill.source: return self.calendarEnabled
            case HealthStatus.source: return self.healthEnabled
            case "plugins": return self.pluginsEnabled
            default: return self.readingOn[row.name] ?? self.set.sources[row.name]?.enabled ?? true
            }
        }, set: { on in
            switch row.name {
            case "sitting": self.controller?.setSitting(on)
            case CalendarPill.source: self.controller?.setCalendar(on)
            case HealthStatus.source: self.controller?.setHealth(on)
            case "plugins": self.controller?.setPlugins(on)
            default:
                if self.readingOn[row.name] != nil { self.controller?.setReading(row.name, on) } else { self.prefs(row.name) { $0.enabled = on } }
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
        if row.name == "plugins" { return pluginsNote }
        if row.last.isEmpty, let title = readingTitles[row.name] { return title }
        if row.last.isEmpty, row.name == Controller.phone { return "Messages sent with the Send to Glowline action in Shortcuts on your iPhone. Needs Health from iPhone on." }
        if row.last.isEmpty { return row.name == "sitting" ? "Reminds you to move after a long stretch at the keyboard" : "Nothing received since Glowline started" }
        guard let at = row.at else { return row.last }
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return "\(row.last)  ·  \(f.string(from: at))"
    }

    func pills(in zone: Zone) -> [PillRow] {
        pills.filter { $0.zone == zone }
    }

    func pillOn(_ row: PillRow) -> Binding<Bool> {
        Binding(get: { row.enabled }, set: { on in self.controller?.setPill(source: row.source, id: row.id, enabled: on) })
    }

    func pillZone(_ row: PillRow) -> Binding<Zone> {
        Binding(get: { row.zone }, set: { z in
            if z != row.zone { self.controller?.movePill(source: row.source, id: row.id, zone: z, index: Int.max) }
        })
    }

    func movePills(in zone: Zone, from: IndexSet, to: Int) {
        let rows = pills(in: zone)
        guard let i = from.first, rows.indices.contains(i) else { return }
        let row = rows[i]
        controller?.movePill(source: row.source, id: row.id, zone: zone, index: to > i ? to - 1 : to)
    }

    func goal(_ metric: String) -> Binding<String> {
        Binding(get: {
            guard let v = self.set.goals[metric] else { return "" }
            return v == v.rounded() ? String(Int(v)) : String(v)
        }, set: { s in
            self.controller?.setGoal(metric, Double(s.trimmingCharacters(in: .whitespaces)))
        })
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

    func addTemplate(_ template: Rule) {
        var r = template
        r.id = UUID().uuidString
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
            PillsTab(model: model).tabItem { Label("Pills", systemImage: "capsule") }.tag("pills")
            RulesTab(model: model).tabItem { Label("Rules", systemImage: "list.bullet.rectangle") }.tag("rules")
            QuietTab(model: model).tabItem { Label("Quiet hours", systemImage: "moon") }.tag("quiet")
            AppearanceTab(model: model).tabItem { Label("Appearance", systemImage: "paintbrush") }.tag("appearance")
            AnimationSettingsView().tabItem { Label("Animations", systemImage: "sparkles") }.tag("animations")
            LayoutSettingsView().tabItem { Label("Layout", systemImage: "rectangle.3.group") }.tag("layout")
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
            SourceOptions(model: model)
        }
        .padding(.top, 8)
    }
}

struct SourceOptions: View {
    @ObservedObject var model: SettingsModel
    @State private var zones = ""
    @State private var city = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("World clock zones").frame(width: 130, alignment: .leading)
                TextField("Asia/Tokyo, HQ=America/New_York", text: $zones).onSubmit { model.applyZones(zones) }
                Button("Apply") { model.applyZones(zones) }
                Toggle("12 hour", isOn: Binding(get: { model.clockTwelveHour }, set: { model.apply(.clockTwelveHour, $0) }))
            }
            HStack(spacing: 8) {
                Text("Weather place").frame(width: 130, alignment: .leading)
                TextField("A city name", text: $city).onSubmit { model.apply(.weatherCity, city) }
                Button("Apply") { model.apply(.weatherCity, city) }
                Toggle("Fahrenheit", isOn: Binding(get: { model.weatherFahrenheit }, set: { model.apply(.weatherFahrenheit, $0) }))
            }
            if !model.optionsNote.isEmpty { Text(model.optionsNote).font(.caption).foregroundStyle(.orange) }
        }
        .onAppear {
            zones = model.clockZones
            city = model.weatherCity
        }
        .onChange(of: model.clockZones) { zones = $0 }
        .onChange(of: model.weatherCity) { city = $0 }
    }
}

struct PillsTab: View {
    @ObservedObject var model: SettingsModel

    func title(_ zone: Zone) -> String {
        switch zone {
        case .left: return "Left"
        case .center: return "Center"
        case .right: return "Right"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Every pill the bar knows. Switch one off to hide it, drag to set the order inside a zone, or pick another zone. Your order wins over the order things arrive in.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            FileErrorNote(model: model)
            ScrollViewReader { proxy in
                List {
                    ForEach(Zone.allCases, id: \.self) { zone in
                        Section(title(zone)) {
                            if model.pills(in: zone).isEmpty {
                                Text("Nothing here yet").font(.caption).foregroundStyle(.secondary)
                            }
                            ForEach(model.pills(in: zone), id: \.key) { row in
                                HStack(spacing: 12) {
                                    Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                                    Toggle("", isOn: model.pillOn(row)).labelsHidden().toggleStyle(.switch).controlSize(.small)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(row.label).fontWeight(.medium)
                                        Text(row.title + (model.readingTitles[row.source].map { "  ·  " + ($0.split(separator: ":").first.map(String.init) ?? $0) } ?? "") + (row.live ? "" : "  ·  not on the bar right now")).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    IconPickerButton(current: row.icon) { model.controller?.setPillIcon(source: row.source, id: row.id, icon: $0) }
                                    ChartToggle(source: row.source, id: row.id)
                                    Picker("Zone", selection: model.pillZone(row)) {
                                        ForEach(Zone.allCases, id: \.self) { Text(title($0)).tag($0) }
                                    }
                                    .labelsHidden()
                                    .frame(width: 110)
                                }
                                .opacity(row.enabled ? 1 : 0.5)
                                .padding(.vertical, 2)
                                .listRowBackground(model.focusPill == row.key ? Color.accentColor.opacity(0.18) : nil)
                                .id(row.key)
                            }
                            .onMove { from, to in model.movePills(in: zone, from: from, to: to) }
                        }
                    }
                }
                .onAppear { if let k = model.focusPill { proxy.scrollTo(k, anchor: .center) } }
                .onChange(of: model.focusPill) { _, k in if let k { proxy.scrollTo(k, anchor: .center) } }
            }
            HStack(spacing: 10) {
                Text(model.hiddenNote).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Show all hidden and muted pills") { model.controller?.showAllPills() }.disabled(!model.anyHidden)
            }
            HStack(spacing: 10) {
                Text("Daily goals")
                Text("Steps").foregroundStyle(.secondary)
                TextField("8000", text: model.goal("steps")).frame(width: 80)
                Text("Stand hours").foregroundStyle(.secondary)
                TextField("12", text: model.goal("stand")).frame(width: 60)
                Text("Water (ml)").foregroundStyle(.secondary)
                TextField("2000", text: model.goal("water")).frame(width: 70)
                Spacer()
            }
            HistoryControls()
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
                        Menu("Add template...") {
                            ForEach(RuleSet.templates) { template in
                                Button(template.name) { model.addTemplate(template) }
                            }
                        }
                        .controlSize(.small)
                        .fixedSize()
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
            Section("And its value") {
                TextField("Is the measure", text: text($rule.metric), prompt: Text("steps, stand, battery, any metric name"))
                TextField("Is in state", text: text($rule.state), prompt: Text("ON, OFF, WI-FI, CRITICAL"))
                TextField("Is below", text: number($rule.below))
                TextField("Is at least", text: number($rule.atLeast))
                TextField("Is above", text: number($rule.above))
                TextField("Is at most", text: number($rule.atMost))
                TextField("Has reached this percent of its goal", text: number($rule.goalPercent))
                Picker("For the time of day is", selection: $rule.pace) {
                    Text("Not checked").tag(Pace?.none)
                    Text("Behind").tag(Pace?.some(.behind))
                    Text("Ahead").tag(Pace?.some(.ahead))
                }
                TextField("Only after", text: text($rule.after), prompt: Text("15:00"))
                TextField("Only before", text: text($rule.before), prompt: Text("22:00"))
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
                    TextField("Icon in front", text: text($rule.setIcon), prompt: Text("any emoji or short text"))
                    TextField("Mark at the end", text: text($rule.setMark), prompt: Text("\u{2713}  \u{26A0}\u{FE0F}  \u{2639}\u{FE0F}  \u{1F642}"))
                    TextField("Text", text: text($rule.template), prompt: Text("as sent, or {value} of {goal} {label} ({percent}%)"))
                }
                if rule.action == .escalate {
                    Picker("Strip effect", selection: Binding(get: { rule.effect ?? .needs }, set: { rule.effect = $0 })) {
                        ForEach(Effect.allCases.filter { $0 != .idle }.reversed(), id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    TextField("For seconds", text: number($rule.seconds), prompt: Text("10"))
                }
                Toggle("Keep checking the rules below this one", isOn: $rule.goesOn)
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

struct ThemeSelectorSection: View {
    @ObservedObject var store = LooksStore.shared

    var active: ThemePreset? {
        Themes.matching(store.looks)
    }

    var body: some View {
        Section("Theme") {
            HStack(spacing: 6) {
                ForEach(Themes.all) { theme in
                    if active?.id == theme.id {
                        Button(theme.name) { store.update { $0 = theme.looks } }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                    } else {
                        Button(theme.name) { store.update { $0 = theme.looks } }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }
            }
            Text(active?.summary ?? "Pick a preset to apply coordinated strip animations and pill styles in one click.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct AppearanceTab: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            StartupSection()
            ThemeSelectorSection()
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
            Section("Pills") {
                Toggle("Pills are clickable", isOn: Binding(get: { model.clickable }, set: { model.controller?.setClickable($0) }))
                Text("Click a pill to open it, right click for options. Off makes the whole bar ignore the mouse again. The strip and empty areas never take clicks either way.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Icons") {
                Picker("Icon set", selection: Binding(get: { model.iconSet }, set: { model.controller?.setIconSet($0) })) {
                    ForEach(IconSet.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Text("Symbols draws crisp system icons matched to the pill text. Emoji shows what each source sends. None keeps the status dot only. Any pill can get its own icon in Pills.")
                    .font(.caption).foregroundStyle(.secondary)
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
