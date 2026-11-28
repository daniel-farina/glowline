import Foundation

public struct PillAction: Equatable, Sendable {
    public var title: String
    public var open: String

    public init(title: String, open: String) {
        self.title = title
        self.open = open
    }
}

public enum Actions {
    public static let limit = 4
    public static let titleLimit = 40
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

    public static func parse(_ line: String) -> (key: String, actions: [PillAction])? {
        guard let data = line.data(using: .utf8),
              let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              o["op"] as? String == "pill",
              let source = o["source"] as? String, !source.isEmpty,
              let id = o["id"] as? String, !id.isEmpty else { return nil }
        var out: [PillAction] = []
        for item in (o["actions"] as? [Any]) ?? [] {
            guard out.count < limit, let a = item as? [String: Any],
                  let title = (a["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty,
                  let open = a["open"] as? String, url(open) != nil else { continue }
            out.append(PillAction(title: String(title.prefix(titleLimit)), open: open))
        }
        return (Pill.key(source, id), out)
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
