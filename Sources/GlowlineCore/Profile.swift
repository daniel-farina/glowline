import Foundation

public struct ProfileError: Error, Equatable, CustomStringConvertible {
    public let description: String
    public init(_ description: String) { self.description = description }
}

private enum JSONValue: Codable, Equatable, Sendable {
    case object([String: JSONValue])
    case array([JSONValue])
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let b = try? c.decode(Bool.self) {
            self = .bool(b)
        } else if let i = try? c.decode(Int.self) {
            self = .int(i)
        } else if let d = try? c.decode(Double.self) {
            self = .double(d)
        } else if let s = try? c.decode(String.self) {
            self = .string(s)
        } else if let a = try? c.decode([JSONValue].self) {
            self = .array(a)
        } else if let o = try? c.decode([String: JSONValue].self) {
            self = .object(o)
        } else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "unsupported JSON value")
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case let .object(o): try c.encode(o)
        case let .array(a): try c.encode(a)
        case let .string(s): try c.encode(s)
        case let .int(i): try c.encode(i)
        case let .double(d): try c.encode(d)
        case let .bool(b): try c.encode(b)
        case .null: try c.encodeNil()
        }
    }

    func stripping(_ keys: Set<String>) -> JSONValue {
        switch self {
        case let .object(o):
            var out: [String: JSONValue] = [:]
            for (k, v) in o where !keys.contains(k.lowercased()) {
                out[k] = v.stripping(keys)
            }
            return .object(out)
        case let .array(a):
            return .array(a.map { $0.stripping(keys) })
        default:
            return self
        }
    }

    func encoded() -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return (try? enc.encode(self)) ?? Data("{}".utf8)
    }

    static func decode(_ data: Data) -> JSONValue {
        (try? JSONDecoder().decode(JSONValue.self, from: data)) ?? .object([:])
    }
}

public struct GlowlineProfile: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public static let strippedKeys: Set<String> = [
        "email", "username", "user", "deviceid", "token", "secret", "password", "apikey",
        "home", "socket", "weathercity", "weatherlatitude", "weatherlongitude", "muteduntil",
    ]

    public var version: Int
    public var name: String
    public var rules: RuleSet
    public var animations: Data
    public var layout: LayoutSettings

    public init(version: Int = currentVersion, name: String = "Glowline Profile", rules: RuleSet = RuleSet(),
                animations: Data = Looks.standard.data, layout: LayoutSettings = LayoutSettings()) {
        self.version = version
        self.name = name
        self.rules = rules
        self.animations = JSONValue.decode(animations).encoded()
        self.layout = layout
    }

    enum CodingKeys: String, CodingKey {
        case version, name, rules, animations, layout
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? GlowlineProfile.currentVersion
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Glowline Profile"
        rules = try c.decodeIfPresent(RuleSet.self, forKey: .rules) ?? RuleSet()
        if let anim = try c.decodeIfPresent(JSONValue.self, forKey: .animations) {
            animations = anim.stripping(GlowlineProfile.strippedKeys).encoded()
        } else {
            animations = JSONValue.decode(Looks.standard.data).encoded()
        }
        layout = try c.decodeIfPresent(LayoutSettings.self, forKey: .layout) ?? LayoutSettings()
    }

    public func encode(to encoder: Encoder) throws {
        let clean = sanitized()
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(clean.version, forKey: .version)
        try c.encode(clean.name, forKey: .name)
        try c.encode(clean.rules, forKey: .rules)
        try c.encode(JSONValue.decode(clean.animations), forKey: .animations)
        try c.encode(clean.layout, forKey: .layout)
    }

    public func sanitized() -> GlowlineProfile {
        var cleanRules = rules
        cleanRules.pills = cleanRules.pills.map { p in
            var copy = p
            copy.mutedUntil = nil
            return copy
        }
        var cleanLayout = layout
        cleanLayout.useAccessibility = false
        let cleanAnim = JSONValue.decode(animations).stripping(GlowlineProfile.strippedKeys).encoded()
        var out = self
        out.rules = cleanRules
        out.animations = cleanAnim
        out.layout = cleanLayout
        return out
    }

    public func json() -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return ((try? enc.encode(sanitized())) ?? Data("{}".utf8)) + Data("\n".utf8)
    }

    public static func parse(_ data: Data) throws -> GlowlineProfile {
        let profile: GlowlineProfile
        do {
            profile = try JSONDecoder().decode(GlowlineProfile.self, from: data)
        } catch {
            throw ProfileError("the file is not a valid Glowline profile")
        }
        guard profile.version == currentVersion else {
            throw ProfileError("unsupported profile version \(profile.version), expected \(currentVersion)")
        }
        let problems = profile.rules.problems
        if !problems.isEmpty {
            throw ProfileError(problems.joined(separator: "\n"))
        }
        return profile.sanitized()
    }

    public static func capture(name: String = "Glowline Profile", rulesPath: String = Paths.rules,
                               animationsPath: String = Looks.path, layoutPath: String = Paths.layout) -> GlowlineProfile {
        let fm = FileManager.default
        let rules = fm.contents(atPath: rulesPath).flatMap { try? RuleSet.parse($0) } ?? RuleSet()
        let animations = fm.contents(atPath: animationsPath) ?? Looks.standard.data
        let layout = fm.contents(atPath: layoutPath).flatMap { try? JSONDecoder().decode(LayoutSettings.self, from: $0) } ?? LayoutSettings()
        return GlowlineProfile(name: name, rules: rules, animations: animations, layout: layout).sanitized()
    }

    public func apply(rulesPath: String = Paths.rules, animationsPath: String = Looks.path, layoutPath: String = Paths.layout) throws {
        let clean = sanitized()
        let problems = clean.rules.problems
        if !problems.isEmpty {
            throw ProfileError(problems.joined(separator: "\n"))
        }
        let fm = FileManager.default
        for path in [rulesPath, animationsPath, layoutPath] {
            let dir = (path as NSString).deletingLastPathComponent
            try fm.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try clean.rules.json().write(to: URL(fileURLWithPath: rulesPath), options: [.atomic])
        try (clean.animations + Data("\n".utf8)).write(to: URL(fileURLWithPath: animationsPath), options: [.atomic])
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let layoutData = try enc.encode(clean.layout) + Data("\n".utf8)
        try layoutData.write(to: URL(fileURLWithPath: layoutPath), options: [.atomic])
    }
}
