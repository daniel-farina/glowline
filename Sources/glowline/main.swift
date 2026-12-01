import Foundation
import GlowlineCore

let usage = """
glowline: drive the Glowline strip and pills

  glowline strip <effect> [--source NAME] [--ttl SECONDS]
      effects: \(Effect.allCases.map(\.rawValue).joined(separator: ", "))
  glowline pill add --id ID --text TEXT [--kind KIND] [--zone ZONE] [--ttl SECONDS] [--open URL] [--source NAME]
      kinds: \(Kind.allCases.map(\.rawValue).joined(separator: ", "))
      zones: \(Zone.allCases.map(\.rawValue).joined(separator: ", "))
  glowline pill add --id ID --value NUMBER [--metric NAME] [--unit UNIT] [--label LABEL] [--icon ICON] [--goal NUMBER] [--nature quantity|gauge|state] [--states A,B,C] [--text TEXT] ...
      a measured pill: rules can judge its value, and the text is made from the value when left out
  glowline pill rm --id ID [--source NAME]
  glowline clear [--source NAME]
  glowline notify --text TEXT [--title TITLE] [--kind KIND] [--zone ZONE] [--ttl SECONDS] [--id ID] [--source NAME]
      a short message that leaves by itself after 10 seconds; the default source is "notify"
  glowline sources
  glowline sources enable NAME | disable NAME
      built in: sitting, calendar, health, phone, battery, system, network, focus, clock, weather, plugins
  glowline focus start [MINUTES] | break [MINUTES] | pause | resume | cancel
      a focus countdown in the center of the bar; 25 minutes of focus and 5 of break unless given
  glowline clock list | add ZONE | rm ZONE | clear | --twelve-hour on|off
      ZONE is a name like Asia/Tokyo, or LABEL=Asia/Tokyo
  glowline weather --city NAME | --lat N --lon N | --fahrenheit on|off | off
      weather comes from Open-Meteo for the place you give; nothing is fetched until a place is set
  glowline water AMOUNT | undo | glass ML | presets [set LIST | reset]
      logs water: 250, 250ml, 0.5l, 1.5l, 8oz, sip, bottle, "1 glass". Shown on the bar at once and written to Apple Health by the iPhone app.
      undo removes the last entry while the iPhone has not written it yet; glass sets the size of a glass (250 ml unless changed)
      presets lists or updates the quick-log buttons (e.g. 100,250,500,1000,1500 or Sip=100ml,Cup=250ml,Bottle=1.5l)
  glowline pills list
  glowline pills enable SOURCE/ID
  glowline pills disable SOURCE/ID
  glowline pills move SOURCE/ID [--zone ZONE] [--position N]
  glowline pills show --all
      position counts from 1 inside the zone; without it the pill goes to the end
  glowline rules list | path | check
  glowline rules add --file FILE [--owner NAME]
      adds the rules in FILE, tagged with the owner, replacing that owner's earlier rules
  glowline rules remove --owner NAME
  glowline icons [SEARCH] | --set symbols|emoji|none
      lists icon names for pills; any SF Symbol name works, and --set picks what the bar draws
  glowline pills icon SOURCE/ID NAME | default
  glowline history status | clear | on | off | refresh
      the history kept on this Mac for charts; values are never printed
  glowline styles
      lists the strip and pill styles you can choose in Settings, Animations
  glowline theme list | apply ID
      lists or applies a curated strip and pill theme preset
  glowline profile export FILE [--name NAME] | import FILE
      exports or imports rules, animations and layout as a shareable JSON profile
  glowline doctor
      checks daemon connectivity, config files, plugins and health bridge status
  glowline status
  glowline demo
  glowline send '<json>'

The default source is "cli".
"""

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func send(_ line: String, print show: Bool = false) {
    guard let reply = UnixSocket.request(Paths.socket, [line, Command.status.line]) else {
        fail("Glowline is not running (no answer on \(Paths.socket))")
    }
    let o = (try? JSONSerialization.jsonObject(with: Data(reply.utf8))) as? [String: Any]
    if o?["ok"] as? Bool != true {
        fail(o?["error"] as? String ?? reply)
    }
    if show { print(reply) }
}

func send(_ command: Command) {
    do {
        send(try Command.parse(command.line).line)
    } catch {
        fail("\(error)")
    }
}

func loadRules(strict: Bool) -> RuleSet {
    guard let data = FileManager.default.contents(atPath: Paths.rules) else {
        if strict { fail("no rules file at \(Paths.rules)") }
        return RuleSet()
    }
    do {
        return try RuleSet.parse(data)
    } catch {
        fail("\(Paths.rules)\n\(error)")
    }
}

func saveRules(_ set: RuleSet) {
    let p = set.problems
    if !p.isEmpty { fail(p.joined(separator: "\n")) }
    do {
        try FileManager.default.createDirectory(atPath: Paths.home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try set.json().write(to: URL(fileURLWithPath: Paths.rules), options: [.atomic])
    } catch {
        fail("cannot write \(Paths.rules)")
    }
}

var words: [String] = []
var flags: [String: String] = [:]
var args = Array(CommandLine.arguments.dropFirst())
while !args.isEmpty {
    let a = args.removeFirst()
    if a == "-h" || a == "--help" {
        print(usage)
        exit(0)
    }
    if a == "--all" {
        flags["all"] = "1"
    } else if a.hasPrefix("--") {
        guard !args.isEmpty else { fail("\(a) needs a value") }
        flags[String(a.dropFirst(2))] = args.removeFirst()
    } else {
        words.append(a)
    }
}

let source = flags["source"] ?? "cli"

func ttl() -> Double? {
    guard let t = flags["ttl"] else { return nil }
    guard let v = Double(t), v >= 0 else { fail("--ttl must be a number of seconds, 0 for until removed") }
    return v == 0 ? nil : v
}

func need(_ key: String) -> String {
    guard let v = flags[key], !v.isEmpty else { fail("missing --\(key)") }
    return v
}

func pick<T: RawRepresentable & CaseIterable>(_ value: String, _ what: String) -> T where T.RawValue == String {
    guard let r = T(rawValue: value) else {
        fail("unknown \(what) \"\(value)\", expected one of: \(T.allCases.map(\.rawValue).joined(separator: ", "))")
    }
    return r
}

switch words.first {
case "strip":
    guard words.count == 2 else { fail(usage) }
    send(.strip(source: source, effect: pick(words[1], "effect"), ttl: ttl()))
case "pill":
    guard words.count == 2 else { fail(usage) }
    switch words[1] {
    case "add" where Metric.keys.contains(where: { flags[$0] != nil }):
        func number(_ key: String) -> Double? {
            guard let t = flags[key] else { return nil }
            guard let v = Double(t), v.isFinite else { fail("--\(key) must be a number") }
            return v
        }
        let value = number("value")
        let nature: Nature? = flags["nature"].map { pick($0, "nature") }
        let states: [String]? = flags["states"].map {
            $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        }.flatMap { $0.isEmpty ? nil : $0 }
        if value == nil && (flags["text"] ?? "").isEmpty { fail("a pill needs --text or --value") }
        send(.data(DataPill(source: source, id: need("id"), kind: pick(flags["kind"] ?? "info", "kind"), text: flags["text"],
                            zone: pick(flags["zone"] ?? "center", "zone"), ttl: ttl(), open: flags["open"], metric: flags["metric"], value: value,
                            unit: flags["unit"], label: flags["label"], icon: flags["icon"], goal: number("goal"), nature: nature, states: states)))
    case "add":
        send(.pill(source: source, id: need("id"), kind: pick(flags["kind"] ?? "info", "kind"), text: need("text"),
                   zone: pick(flags["zone"] ?? "center", "zone"), ttl: ttl(), open: flags["open"]))
    case "rm":
        send(.unpill(source: source, id: need("id")))
    default:
        fail(usage)
    }
case "clear":
    send(.clear(source: source))
case "notify":
    guard words.count == 1 else { fail(usage) }
    let title = flags["title"] ?? ""
    let body = flags["text"] ?? ""
    guard !title.isEmpty || !body.isEmpty else { fail("missing --text") }
    let text = title.isEmpty || body.isEmpty ? title + body : title + ": " + body
    let life: Double? = flags["ttl"] == nil ? 10 : ttl()
    send(.pill(source: flags["source"] ?? "notify", id: flags["id"] ?? (title.isEmpty ? "note" : title.lowercased()), kind: pick(flags["kind"] ?? "info", "kind"),
               text: text, zone: pick(flags["zone"] ?? "center", "zone"), ttl: life, open: flags["open"]))
case "sources" where words.count > 1:
    guard words.count == 3, ["enable", "disable"].contains(words[1]) else { fail(usage) }
    send(Control.source(id: words[2], on: words[1] == "enable").line)
case "focus":
    guard words.count >= 2, words.count <= 3 else { fail(usage) }
    func minutes(_ fallback: Double) -> Double {
        guard words.count == 3 else { return fallback }
        guard let m = Double(words[2]), m > 0, m <= Control.maxMinutes else { fail("minutes must be a number more than 0") }
        return m
    }
    switch words[1] {
    case "start": send(Control.focus(.start(minutes: minutes(25))).line)
    case "break", "rest": send(Control.focus(.rest(minutes: minutes(5))).line)
    case "pause" where words.count == 2: send(Control.focus(.pause).line)
    case "resume" where words.count == 2: send(Control.focus(.resume).line)
    case "cancel" where words.count == 2, "stop" where words.count == 2: send(Control.focus(.cancel).line)
    default: fail(usage)
    }
case "clock":
    func onOff(_ v: String, _ flag: String) -> Bool {
        guard v == "on" || v == "off" else { fail("--\(flag) takes on or off") }
        return v == "on"
    }
    if let t = flags["twelve-hour"] { send(Control.config(key: Control.Key.clockTwelveHour.rawValue, value: .flag(onOff(t, "twelve-hour"))).line) }
    guard let reply = UnixSocket.request(Paths.socket, [Command.status.line]),
          let o = (try? JSONSerialization.jsonObject(with: Data(reply.utf8))) as? [String: Any] else {
        fail("Glowline is not running (no answer on \(Paths.socket))")
    }
    var zones = (o["clockZones"] as? [String]) ?? []
    func save() {
        let line = Control.config(key: Control.Key.clockZones.rawValue, value: zones.isEmpty ? .none : .list(zones)).line
        do { _ = try Control.parse(line) } catch { fail("\(error)") }
        send(line)
    }
    switch words.count > 1 ? words[1] : (flags["twelve-hour"] == nil ? "" : "done") {
    case "list":
        if zones.isEmpty { print("no time zones listed") }
        zones.forEach { print($0) }
    case "add":
        guard words.count == 3 else { fail(usage) }
        if !zones.contains(words[2]) { zones.append(words[2]) }
        save()
    case "rm":
        guard words.count == 3 else { fail(usage) }
        zones.removeAll { $0 == words[2] || $0.hasSuffix("=" + words[2]) || $0.hasPrefix(words[2] + "=") }
        save()
    case "clear":
        zones = []
        save()
    case "done":
        break
    default:
        fail(usage)
    }
case "water":
    guard words.count >= 2 else { fail(usage) }
    func ask(_ line: String) -> [String: Any] {
        guard let reply = UnixSocket.request(Paths.socket, [line]),
              let o = (try? JSONSerialization.jsonObject(with: Data(reply.utf8))) as? [String: Any] else {
            fail("Glowline is not running (no answer on \(Paths.socket))")
        }
        if o["ok"] as? Bool != true { fail(o["error"] as? String ?? reply) }
        return o
    }
    if words[1] == "undo" {
        guard words.count == 2 else { fail(usage) }
        let o = ask(Control.water(.undo).line)
        print("Removing the last entry (\(WaterAmount.describe(o["undoing"] as? Double ?? 0))).")
        break
    }
    if words[1] == "presets" {
        if words.count == 2 {
            let status = ask(Command.status.line)
            let raw = (status["water"] as? [String: Any])?["presets"] as? [[String: Any]]
            let presets: [WaterPreset]
            if let raw, !raw.isEmpty {
                presets = raw.enumerated().compactMap { i, d in
                    guard let label = d["label"] as? String, let ml = d["ml"] as? Double else { return nil }
                    let id = d["id"] as? String ?? "preset-\(i)"
                    let sym = d["symbol"] as? String ?? WaterPreset.symbol(for: ml)
                    return WaterPreset(id: id, label: label, milliliters: ml, symbol: sym)
                }
            } else {
                presets = WaterPreset.defaults()
            }
            for (i, p) in presets.enumerated() {
                print("\(i + 1). \(p.label.padding(toLength: 14, withPad: " ", startingAt: 0))  \(WaterAmount.short(p.milliliters))")
            }
            break
        }
        if words.count == 3, words[2] == "reset" {
            send(Control.config(key: Control.Key.waterPresets.rawValue, value: .none).line)
            print("Water presets reset to defaults.")
            break
        }
        if words.count >= 4, words[2] == "set" {
            let spec = words.dropFirst(3).joined(separator: " ")
            guard let parsed = WaterPreset.parseList(spec) else {
                fail("cannot read \"\(spec)\" as water presets. Try 100,250,500,1000,1500 or Sip=100ml,Cup=250ml,Bottle=1.5l")
            }
            let line = Control.config(key: Control.Key.waterPresets.rawValue, value: .text(spec)).line
            do { _ = try Control.parse(line) } catch { fail("\(error)") }
            send(line)
            print("Water presets: " + parsed.map { "\($0.label) (\(WaterAmount.short($0.milliliters)))" }.joined(separator: ", ") + ".")
            break
        }
        fail(usage)
    }
    if words[1] == "glass" {
        guard words.count == 3, let ml = WaterAmount.parse(words[2]), ml >= WaterAmount.minGlass, ml <= WaterAmount.maxGlass else {
            fail("glass takes a size between \(Int(WaterAmount.minGlass)) and \(Int(WaterAmount.maxGlass)) ml, such as 300 or 10oz")
        }
        send(Control.config(key: Control.Key.waterGlass.rawValue, value: .number(ml)).line)
        print("A glass is now \(WaterAmount.describe(ml)).")
        break
    }
    let text = words.dropFirst().joined(separator: " ")
    let status = ask(Command.status.line)
    let glass = WaterAmount.glass((status["water"] as? [String: Any])?["glass"] as? Double)
    guard let ml = WaterAmount.parse(text, glass: glass) else {
        fail("cannot read \"\(text)\" as an amount. Try 250, 250ml, 0.5l, 8oz or \"1 glass\" (at most \(Int(WaterAmount.maximum)) ml)")
    }
    let o = ask(Control.water(.log(milliliters: ml)).line)
    print("Logged \(WaterAmount.describe(ml)). \(o["note"] as? String ?? "")")
case "weather":
    func config(_ key: Control.Key, _ value: ConfigValue) {
        let line = Control.config(key: key.rawValue, value: value).line
        do { _ = try Control.parse(line) } catch { fail("\(error)") }
        send(line)
    }
    if words.count == 2, words[1] == "off" {
        config(.weatherCity, .none)
        config(.weatherLatitude, .none)
        config(.weatherLongitude, .none)
        send(Control.source(id: "weather", on: false).line)
        break
    }
    guard words.count == 1, flags["city"] != nil || flags["lat"] != nil || flags["lon"] != nil || flags["fahrenheit"] != nil else { fail(usage) }
    if let f = flags["fahrenheit"] {
        guard f == "on" || f == "off" else { fail("--fahrenheit takes on or off") }
        config(.weatherFahrenheit, .flag(f == "on"))
    }
    if flags["lat"] != nil || flags["lon"] != nil {
        guard let lat = Double(need("lat")), let lon = Double(need("lon")) else { fail("--lat and --lon must be numbers") }
        config(.weatherCity, .none)
        config(.weatherLatitude, .number(lat))
        config(.weatherLongitude, .number(lon))
    }
    if let city = flags["city"] { config(.weatherCity, .text(city)) }
    if flags["city"] != nil || flags["lat"] != nil { send(Control.source(id: "weather", on: true).line) }
case "styles":
    print(stylesText())
case "theme":
    guard words.count >= 2 else { fail(usage) }
    switch words[1] {
    case "list":
        guard words.count == 2 else { fail(usage) }
        for theme in Themes.all {
            print("\(theme.id.padding(toLength: 14, withPad: " ", startingAt: 0))  \(theme.name.padding(toLength: 14, withPad: " ", startingAt: 0))  \(theme.summary)")
        }
    case "apply":
        guard words.count == 3 else { fail(usage) }
        guard let theme = Themes.find(words[2]) else {
            let valid = Themes.all.map(\.id).joined(separator: ", ")
            fail("unknown theme \"\(words[2])\", expected one of: \(valid)")
        }
        guard theme.looks.save() else { fail("cannot write \(Looks.path)") }
        print("Applied theme \(theme.name) (\(theme.id)) to \(Looks.path)")
    default:
        fail(usage)
    }
case "profile":
    guard words.count == 3 else { fail(usage) }
    let targetPath = words[2]
    switch words[1] {
    case "export":
        let name = flags["name"] ?? "Glowline Profile"
        let profile = GlowlineProfile.capture(name: name)
        let url = URL(fileURLWithPath: targetPath)
        do {
            let dir = url.deletingLastPathComponent().path
            if !dir.isEmpty {
                try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            }
            try profile.json().write(to: url, options: [.atomic])
            print("Exported profile \"\(profile.name)\" to \(targetPath)")
        } catch {
            fail("cannot write \(targetPath): \(error.localizedDescription)")
        }
    case "import":
        guard let data = FileManager.default.contents(atPath: targetPath) else {
            fail("cannot read \(targetPath)")
        }
        do {
            let profile = try GlowlineProfile.parse(data)
            try profile.apply()
            print("Imported profile \"\(profile.name)\" (\(profile.rules.rules.count) rules)")
        } catch {
            fail("\(error)")
        }
    default:
        fail(usage)
    }
case "doctor":
    guard words.count == 1 else { fail(usage) }
    let fm = FileManager.default
    let statusReply = UnixSocket.request(Paths.socket, [Command.status.line])
        .flatMap { (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: Any] }
    let running = statusReply?["ok"] as? Bool == true
    print("daemon:          \(running ? "running" : "not running") (\(Paths.socket))")
    if let daemonVersion = statusReply?["version"] as? String {
        print("version:         cli \(version), daemon \(daemonVersion)")
    } else {
        print("version:         cli \(version)")
    }
    if let rulesData = fm.contents(atPath: Paths.rules) {
        do {
            let set = try RuleSet.parse(rulesData)
            print("rules.json:      ok (\(set.rules.count) rules, \(set.sources.count) source overrides)")
        } catch {
            print("rules.json:      invalid (\(error))")
        }
    } else {
        print("rules.json:      not created yet (using defaults)")
    }
    if let animData = fm.contents(atPath: Looks.path) {
        let parsed = Looks.parse(animData)
        if parsed.problems.isEmpty {
            let themeNote = Themes.matching(parsed.looks).map { ", theme \($0.id)" } ?? ""
            print("animations.json: ok\(themeNote)")
        } else {
            print("animations.json: \(parsed.problems.count) problem(s): \(parsed.problems.joined(separator: "; "))")
        }
    } else {
        print("animations.json: not created yet (using standard theme)")
    }
    if let layoutData = fm.contents(atPath: Paths.layout) {
        if let decoded = try? JSONDecoder().decode(LayoutSettings.self, from: layoutData) {
            print("layout.json:     ok (displays: \(decoded.displays.rawValue), compact: \(decoded.compact.rawValue))")
        } else {
            print("layout.json:     invalid JSON")
        }
    } else {
        print("layout.json:     not created yet (using defaults)")
    }
    var isDir: ObjCBool = false
    let pluginsDirExists = fm.fileExists(atPath: Paths.plugins, isDirectory: &isDir) && isDir.boolValue
    let discoveredPlugins = PluginSpec.discover(in: Paths.plugins)
    let pluginsState: String
    if let p = statusReply?["plugins"] as? [String: Any], let on = p["enabled"] as? Bool {
        pluginsState = on ? "enabled" : "disabled"
    } else {
        pluginsState = "daemon stopped"
    }
    print("plugins:         \(pluginsDirExists ? "\(discoveredPlugins.count) executable" : "folder missing") (\(pluginsState), \(Paths.plugins))")
    if let h = statusReply?["health"] as? [String: Any] {
        let state = h["state"] as? String ?? "unknown"
        let detail = h["detail"] as? String ?? ""
        print("health bridge:   \(state)\(detail.isEmpty ? "" : " - \(detail)")")
    } else {
        print("health bridge:   unavailable (daemon not running)")
    }
case "icons":
    if let pick = flags["set"] {
        let line = Control.config(key: Control.Key.iconSet.rawValue, value: .text(pick)).line
        do { _ = try Control.parse(line) } catch { fail("\(error)") }
        send(line)
    } else {
        print(Icons.text(words.count > 1 ? words[1...].joined(separator: " ") : nil))
    }
case "sources":
    guard let reply = UnixSocket.request(Paths.socket, [Command.status.line]),
          let o = (try? JSONSerialization.jsonObject(with: Data(reply.utf8))) as? [String: Any],
          let known = o["known"] as? [String: [String: Any]] else {
        fail("Glowline is not running (no answer on \(Paths.socket))")
    }
    for name in known.keys.sorted() {
        let k = known[name] ?? [:]
        let on = k["enabled"] as? Bool == false ? "off" : "on "
        let zone = (k["zone"] as? String).map { "zone " + $0 } ?? "zone as sent"
        let last = (k["last"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "nothing received yet"
        print("\(on)  \(name.padding(toLength: 18, withPad: " ", startingAt: 0))  \(zone.padding(toLength: 13, withPad: " ", startingAt: 0))  \(last)")
    }
case "pills":
    guard words.count >= 2 else { fail(usage) }
    let live = UnixSocket.request(Paths.socket, [Command.status.line])
        .flatMap { (try? JSONSerialization.jsonObject(with: Data($0.utf8))) as? [String: Any] }
    let rows = (live?["pills"] as? [[String: Any]]) ?? []
    func target() -> (source: String, id: String) {
        guard words.count == 3 else { fail(usage) }
        let parts = words[2].split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { fail("name the pill as SOURCE/ID, for example health/steps") }
        return (source: parts[0], id: parts[1])
    }
    switch words[1] {
    case "list":
        guard live != nil else { fail("Glowline is not running (no answer on \(Paths.socket))") }
        if rows.isEmpty { print("no pills known yet") }
        for r in rows {
            let name = "\(r["source"] as? String ?? "")/\(r["id"] as? String ?? "")"
            let on = r["enabled"] as? Bool == false ? "off" : "on "
            let zone = (r["zone"] as? String ?? "").padding(toLength: 6, withPad: " ", startingAt: 0)
            let shown = r["live"] as? Bool == true ? "on the bar" : "not on the bar"
            print("\(on)  \(zone)  \(r["position"] as? Int ?? 0)  \(name.padding(toLength: 28, withPad: " ", startingAt: 0))  \(shown)")
        }
    case "show":
        guard words.count == 2, flags["all"] != nil else { fail(usage) }
        var set = loadRules(strict: false)
        let n = set.showAll()
        if n > 0 { saveRules(set) }
        print(n == 0 ? "nothing was hidden or muted" : "brought back \(n) hidden or muted pills and sources")
    case "icon":
        guard words.count == 4 else { fail(usage) }
        let parts = words[2].split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { fail(usage) }
        var set = loadRules(strict: false)
        set.setPill(source: parts[0], id: parts[1], icon: words[3] == "default" ? nil : words[3])
        saveRules(set)
    case "enable", "disable":
        let t = target()
        var set = loadRules(strict: false)
        set.setPill(source: t.source, id: t.id, enabled: words[1] == "enable")
        saveRules(set)
    case "move":
        let t = target()
        var set = loadRules(strict: false)
        var seen: [(source: String, id: String, zone: Zone, slot: Int, at: Int)] = []
        for (at, r) in rows.enumerated() {
            guard let s = r["source"] as? String, let i = r["id"] as? String else { continue }
            let slot = set.pills.firstIndex { $0.source == s && $0.id == i }
            let z = slot.flatMap { set.pills[$0].zone } ?? Zone(rawValue: r["zone"] as? String ?? "") ?? .center
            seen.append((source: s, id: i, zone: z, slot: slot ?? Int.max, at: at))
        }
        let now = seen.first { $0.source == t.source && $0.id == t.id }
        let zone: Zone = flags["zone"].map { pick($0, "zone") } ?? now?.zone ?? .center
        let order = seen.filter { $0.zone == zone }.sorted { ($0.slot, $0.at) < ($1.slot, $1.at) }.map { (source: $0.source, id: $0.id) }
        var index = Int.max
        if let p = flags["position"] {
            guard let n = Int(p), n >= 1 else { fail("--position counts from 1") }
            index = n - 1
        }
        set.placePill(source: t.source, id: t.id, zone: zone, index: index, order: order)
        saveRules(set)
    default:
        fail(usage)
    }
case "rules":
    guard words.count == 2 else { fail(usage) }
    func load() -> RuleSet { loadRules(strict: words[1] == "check") }
    switch words[1] {
    case "add":
        let path = need("file")
        guard let data = FileManager.default.contents(atPath: path) else { fail("cannot read \(path)") }
        struct Pack: Decodable {
            var owner: String?
            var rules: [Rule]
        }
        let dec = JSONDecoder()
        let pack: Pack
        if let p = try? dec.decode(Pack.self, from: data) {
            pack = p
        } else if let list = try? dec.decode([Rule].self, from: data) {
            pack = Pack(owner: nil, rules: list)
        } else {
            fail("\(path) is not a list of rules, or an object with \"owner\" and \"rules\"")
        }
        guard let owner = flags["owner"] ?? pack.owner, !owner.isEmpty else { fail("name the owner with --owner or an \"owner\" field in the file") }
        var set = load()
        let added = set.merge(pack.rules, owner: owner)
        saveRules(set)
        print("added \(added) rules owned by \(owner)")
    case "remove":
        let owner = need("owner")
        var set = load()
        let gone = set.remove(owner: owner)
        saveRules(set)
        print("removed \(gone) rules owned by \(owner)")
    case "path":
        print(Paths.rules)
    case "check":
        let set = load()
        print("ok: \(set.rules.count) rules, \(set.sources.count) source settings, quiet hours \(set.quietHours.enabled ? "\(set.quietHours.start) to \(set.quietHours.end)" : "off")")
    case "list":
        let set = load()
        for (name, p) in set.sources.sorted(by: { $0.key < $1.key }) {
            print("source \(name): \(p.enabled ? "on" : "off")\(p.zone.map { ", zone " + $0.rawValue } ?? "")")
        }
        print("quiet hours: \(set.quietHours.enabled ? "\(set.quietHours.start) to \(set.quietHours.end)" : "off")")
        for (k, v) in set.goals.sorted(by: { $0.key < $1.key }) { print("goal \(k): \(Metric.number(v))") }
        for p in set.pills where !p.enabled || p.zone != nil {
            print("pill \(p.source)/\(p.id): \(p.enabled ? "on" : "off")\(p.zone.map { ", zone " + $0.rawValue } ?? "")")
        }
        if set.rules.isEmpty { print("no rules: everything shows as sent") }
        for (i, r) in set.rules.enumerated() {
            print("\(i + 1). \(r.enabled ? "" : "(off) ")\(r.owner.map { "[" + $0 + "] " } ?? "")\(r.name.isEmpty ? "" : r.name + ": ")\(r.summary)")
        }
    default:
        fail(usage)
    }
case "history":
    let action = words.count > 1 ? words[1] : "status"
    var o: [String: Any] = ["op": "history"]
    switch action {
    case "status", "clear", "refresh": o["action"] = action
    case "on", "off":
        o["action"] = "keep"
        o["on"] = action == "on"
    default: fail(usage)
    }
    guard let reply = UnixSocket.request(Paths.socket, [encode(o)]) else {
        fail("Glowline is not running (no answer on \(Paths.socket))")
    }
    print(reply)
    if ((try? JSONSerialization.jsonObject(with: Data(reply.utf8))) as? [String: Any])?["ok"] as? Bool != true { exit(1) }
case "status":
    send(Command.status.line, print: true)
case "send":
    guard words.count == 2 else { fail(usage) }
    send(words[1], print: true)
case "demo":
    for step in Demo.steps {
        step.commands.forEach { send($0) }
        Thread.sleep(forTimeInterval: step.seconds)
    }
    Demo.end.forEach { send($0) }
default:
    print(usage)
    exit(words.isEmpty ? 0 : 1)
}
