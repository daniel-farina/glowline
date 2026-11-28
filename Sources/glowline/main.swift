import Foundation
import GlowlineCore

let usage = """
glowline: drive the Glowline strip and pills

  glowline strip <effect> [--source NAME] [--ttl SECONDS]
      effects: \(Effect.allCases.map(\.rawValue).joined(separator: ", "))
  glowline pill add --id ID --text TEXT [--kind KIND] [--zone ZONE] [--ttl SECONDS] [--open URL] [--source NAME]
      kinds: \(Kind.allCases.map(\.rawValue).joined(separator: ", "))
      zones: \(Zone.allCases.map(\.rawValue).joined(separator: ", "))
  glowline pill rm --id ID [--source NAME]
  glowline clear [--source NAME]
  glowline notify --text TEXT [--title TITLE] [--kind KIND] [--zone ZONE] [--ttl SECONDS] [--id ID] [--source NAME]
      a short message that leaves by itself after 10 seconds; the default source is "notify"
  glowline sources
  glowline rules list | path | check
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
case "rules":
    guard words.count == 2 else { fail(usage) }
    func load() -> RuleSet {
        guard let data = FileManager.default.contents(atPath: Paths.rules) else {
            if words[1] == "check" { fail("no rules file at \(Paths.rules)") }
            return RuleSet()
        }
        do {
            return try RuleSet.parse(data)
        } catch {
            fail("\(Paths.rules)\n\(error)")
        }
    }
    switch words[1] {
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
        if set.rules.isEmpty { print("no rules: everything shows as sent") }
        for (i, r) in set.rules.enumerated() {
            print("\(i + 1). \(r.enabled ? "" : "(off) ")\(r.name.isEmpty ? "" : r.name + ": ")\(r.summary)")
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
