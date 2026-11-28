import Foundation

public protocol BuiltInReadingSource: ReadingSource {
    var defaultEnabled: Bool { get }
    var summary: String { get }
}

public enum ReadingFormat {
    public static func percent(_ v: Double) -> String {
        "\(Int(v.rounded()))%"
    }

    public static func bytes(_ v: Double) -> String {
        let gb = v / 1_000_000_000
        if gb >= 1000 { return String(format: "%.1f TB", gb / 1000) }
        if gb >= 100 { return "\(Int(gb.rounded())) GB" }
        if gb >= 1 { return String(format: "%.1f GB", gb) }
        return "\(Int((v / 1_000_000).rounded())) MB"
    }

    public static func countdown(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.up)))
        if s >= 3600 { return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) }
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}
