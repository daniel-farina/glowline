import Foundation
import GlowlineCore

let usage = """
glowline: drive the Glowline strip and pills

  glowline strip <effect> [--source NAME] [--ttl SECONDS]
      effects: \(Effect.allCases.map(\.rawValue).joined(separator: ", "))
  glowline pill add --id ID --text TEXT [--kind KIND] [--zone ZONE] [--ttl SECONDS] [--open URL] [--source NAME]
      kinds: \(Kind.allCases.map(\.rawValue).joined(separator: ", "))
      zones: \(Zone.allCases.map(\.rawValue).joined(separator: ", "))
  glowline pill add --id ID --value NUMBER [--metric NAME] [--unit UNIT] [--label LABEL] [--icon ICON] [--goal NUMBER] [--text TEXT] ...
      a measured pill: rules can judge its value, and the text is made from the value when left out
  glowline pill rm --id ID [--source NAME]
  glowline clear [--source NAME]
  glowline notify --text TEXT [--title TITLE] [--kind KIND] [--zone ZONE] [--ttl SECONDS] [--id ID] [--source NAME]
      a short message that leaves by itself after 10 seconds; the default source is "notify"
  glowline sources
  glowline pills list
  glowline pills enable SOURCE/ID
  glowline pills disable SOURCE/ID
  glowline pills move SOURCE/ID [--zone ZONE] [--position N]
      position counts from 1 inside the zone; without it the pill goes to the end
  glowline rules list | path | check
  glowline rules add --file FILE [--owner NAME]
      adds the rules in FILE, tagged with the owner, replacing that owner's earlier rules
  glowline rules remove --owner NAME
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
    if a.hasPrefix("--") {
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
        if value == nil && (flags["text"] ?? "").isEmpty { fail("a pill needs --text or --value") }
        send(.data(DataPill(source: source, id: need("id"), kind: pick(flags["kind"] ?? "info", "kind"), text: flags["text"],
                            zone: pick(flags["zone"] ?? "center", "zone"), ttl: ttl(), open: flags["open"], metric: flags["metric"], value: value,
                            unit: flags["unit"], label: flags["label"], icon: flags["icon"], goal: number("goal"))))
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
