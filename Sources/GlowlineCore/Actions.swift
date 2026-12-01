import Foundation

public struct PillAction: Equatable, Sendable {
    public var title: String
    public var open: String?
    public var post: String?

    public init(title: String, open: String) {
        self.title = title
        self.open = open
        self.post = nil
    }

    public init(title: String, open: String? = nil, post: String? = nil) {
        self.title = title
        self.open = open
        self.post = post
    }
}

public struct PillMeta: Equatable, Sendable {
    public var key: String
    public var actions: [PillAction]
    public var detail: String?
    public var ephemeral: Bool

    public init(key: String, actions: [PillAction], detail: String?, ephemeral: Bool) {
        self.key = key
        self.actions = actions
        self.detail = detail
        self.ephemeral = ephemeral
    }
}

public enum Actions {
    public static let limit = 4
    public static let titleLimit = 40
    public static let detailLimit = 240
    public static let blocked: Set<String> = [
        "file", "javascript", "data", "vbscript", "blob", "about", "ssh", "sftp", "telnet", "ftp", "smb", "afp", "nfs", "vnc",
        "x-man-page", "applescript", "osascript", "terminal", "iterm2", "shell", "exec",
    ]

    public static func url(_ open: String?) -> URL? {
        guard let open else { return nil }
        let text = open.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 2000, let colon = text.firstIndex(of: ":") else { return nil }
        let scheme = text[..<colon].lowercased()
        guard let first = scheme.first, first.isLetter, first.isASCII,
              scheme.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "+-.".contains($0)) }),
              !blocked.contains(scheme) else { return nil }
        guard let url = URL(string: text), url.scheme?.lowercased() == scheme else { return nil }
        if scheme == "http" || scheme == "https" {
            guard let host = url.host, !host.isEmpty else { return nil }
        }
        return url
    }

    /// Strict loopback-only HTTP POST target for trusted local companion actions (e.g. GodTerm).
    public static func loopbackPostURL(_ raw: String?) -> URL? {
        guard let raw else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 2000, let u = URL(string: text) else { return nil }
        guard u.scheme?.lowercased() == "http" else { return nil }
        guard let host = u.host?.lowercased(), host == "127.0.0.1" || host == "localhost" else { return nil }
        return u
    }

    public static func parseMeta(_ line: String) -> PillMeta? {
        guard let data = line.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              o["op"] as? String == "pill",
              let source = o["source"] as? String, !source.isEmpty,
              let id = o["id"] as? String, !id.isEmpty else { return nil }
        var out: [PillAction] = []
        for item in (o["actions"] as? [Any]) ?? [] {
            guard out.count < limit, let a = item as? [String: Any],
                  let title = (a["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { continue }
            let openStr = (a["open"] as? String).flatMap { url($0) != nil ? $0 : nil }
            let postStr = (a["post"] as? String).flatMap { loopbackPostURL($0) != nil ? $0 : nil }
            guard openStr != nil || postStr != nil else { continue }
            out.append(PillAction(title: String(title.prefix(titleLimit)), open: openStr, post: postStr))
        }
        let rawDetail = (o["detail"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let detail = rawDetail.flatMap { $0.isEmpty ? nil : String($0.prefix(detailLimit)) }
        let ephemeral = (o["ephemeral"] as? Bool) ?? false
        return PillMeta(key: Pill.key(source, id), actions: out, detail: detail, ephemeral: ephemeral)
    }

    public static func parse(_ line: String) -> (key: String, actions: [PillAction])? {
        guard let m = parseMeta(line) else { return nil }
        return (m.key, m.actions)
    }

    public static func age(_ seconds: TimeInterval) -> String {
        let s = Int(max(0, seconds))
        if s < 10 { return "just now" }
        if s < 60 { return "\(s) s ago" }
        if s < 3600 { return "\(s / 60) min ago" }
        if s < 86400 { return "\(s / 3600) h ago" }
        return "\(s / 86400) d ago"
    }
}
