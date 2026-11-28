import Foundation

public enum PillText {
    public static let shortLimit = 12

    static func isNumber(_ token: Substring) -> Bool {
        guard let first = token.first, first.isNumber else { return false }
        return token.allSatisfy { $0.isNumber || ".,:%+-/".contains($0) }
    }

    public static func compact(_ text: String, keepWord: Bool = true) -> String {
        let tokens = text.split(separator: " ", omittingEmptySubsequences: true)
        if let i = tokens.firstIndex(where: isNumber) {
            var out = String(tokens[i])
            if i + 1 < tokens.count, !isNumber(tokens[i + 1]) {
                let next = tokens[i + 1]
                if next.count <= 3 || (keepWord && next.count <= 10) { out += " " + next }
            }
            return out
        }
        guard let first = tokens.first else { return "" }
        let head = first.hasSuffix(":") ? String(first.dropLast()) : String(first)
        if head.count <= shortLimit { return head }
        return String(head.prefix(shortLimit - 1)) + "\u{2026}"
    }

    public static func text(_ text: String, _ form: PillForm) -> String {
        switch form {
        case .full: return text
        case .compact: return compact(text)
        case .icon: return ""
        }
    }
}

public extension Kind {
    var urgent: Bool { self == .critical || self == .blocked || self == .needs }

    var layoutPriority: Int {
        switch self {
        case .critical: return 5
        case .blocked: return 4
        case .needs: return 3
        case .working, .magenta, .violet, .done: return 2
        case .info: return 0
        }
    }
}

public extension Pill {
    func shown(as form: PillForm) -> Pill {
        var q = self
        let sign = icon.flatMap { $0.isEmpty ? nil : $0 }
        switch form {
        case .full:
            return self
        case .compact:
            let short = PillText.compact(body.replacingOccurrences(of: Pill.iconSlot, with: sign ?? ""), keepWord: sign == nil)
            q.text = short == sign ? short : Pill.compose(icon: sign, body: short, mark: mark)
        case .icon:
            q.text = sign ?? ""
        }
        return q
    }

    static func more(_ count: Int, zone: Zone, urgent: Bool) -> Pill {
        Pill(source: "glowline.layout", id: "more." + zone.rawValue, kind: urgent ? .needs : .info, text: "+\(count)", zone: zone, open: nil, expires: nil)
    }
}
