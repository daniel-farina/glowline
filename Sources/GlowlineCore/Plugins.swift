import Foundation

public struct PluginSpec: Equatable, Sendable {
    public static let defaultInterval: TimeInterval = 30
    public static let intervalRange: ClosedRange<TimeInterval> = 5...3600
    public static let defaultZone: Zone = .center
    public static let maxHeaderLines = 12
    public static let sourcePrefix = "plugin."

    public let path: String
    public let name: String
    public let interval: TimeInterval
    public let zone: Zone

    public init(path: String, name: String, interval: TimeInterval = defaultInterval, zone: Zone = defaultZone) {
        self.path = path
        self.name = name
        self.interval = min(max(interval, PluginSpec.intervalRange.lowerBound), PluginSpec.intervalRange.upperBound)
        self.zone = zone
    }

    public var source: String { PluginSpec.sourcePrefix + name }

    public static func defaultName(for path: String) -> String {
        let base = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        let clean = base.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.isEmpty ? "plugin" : String(clean.prefix(40))
    }

    public static func parse(header: String, path: String) -> PluginSpec {
        var name = defaultName(for: path)
        var interval = defaultInterval
        var zone = defaultZone
        let lines = header.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        for raw in lines.prefix(maxHeaderLines) {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("#") else { continue }
            let body = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
            let parts = body.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2 else { continue }
            let key = parts[0].trimmingCharacters(in: .whitespaces).lowercased()
            let value = parts[1].trimmingCharacters(in: .whitespaces)
            guard !value.isEmpty else { continue }
            switch key {
            case "glowline-interval":
                if let n = Double(value), n.isFinite {
                    interval = min(max(n, intervalRange.lowerBound), intervalRange.upperBound)
                }
            case "glowline-zone":
                if let z = Zone(rawValue: value.lowercased()) {
                    zone = z
                }
            case "glowline-name":
                name = String(value.prefix(40))
            default:
                break
            }
        }
        return PluginSpec(path: path, name: name, interval: interval, zone: zone)
    }

    public static func load(at path: String) -> PluginSpec {
        guard let handle = FileHandle(forReadingAtPath: path) else {
            return PluginSpec(path: path, name: defaultName(for: path))
        }
        defer { try? handle.close() }
        let data = handle.readData(ofLength: 4096)
        let text = String(decoding: data, as: UTF8.self)
        return parse(header: text, path: path)
    }

    public static func discover(in directory: String = Paths.plugins) -> [PluginSpec] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(atPath: directory) else { return [] }
        var out: [PluginSpec] = []
        for entry in entries.sorted() where !entry.hasPrefix(".") {
            let full = (directory as NSString).appendingPathComponent(entry)
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: full, isDirectory: &isDir), !isDir.boolValue, fm.isExecutableFile(atPath: full) else { continue }
            out.append(load(at: full))
        }
        return out
    }
}

public enum PluginOutput {
    public static func parse(_ stdout: String, pluginName: String, defaultZone: Zone = .center) -> [Command] {
        let lines = stdout.split(whereSeparator: \.isNewline)
        var commands: [Command] = []
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            if let cmd = try? Command.parse(line) {
                commands.append(cmd)
            } else {
                commands.append(.pill(source: PluginSpec.sourcePrefix + pluginName, id: pluginName, kind: .info,
                                      text: String(line.prefix(Command.maxText)), zone: defaultZone, ttl: nil, open: nil))
            }
        }
        return commands
    }
}
