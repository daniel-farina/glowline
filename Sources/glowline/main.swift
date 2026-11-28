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
