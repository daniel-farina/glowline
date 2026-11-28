import Foundation

public enum Demo {
    public static let source = "demo"

    public struct Step {
        public let seconds: Double
        public let commands: [Command]
    }

    static func step(_ seconds: Double, _ effect: Effect, _ pills: [(Kind, String)]) -> Step {
        var c: [Command] = [.clear(source: source), .strip(source: source, effect: effect, ttl: seconds + 3)]
        for (i, p) in pills.enumerated() {
            c.append(.pill(source: source, id: "p\(i)", kind: p.0, text: p.1, zone: .center, ttl: seconds + 3, open: nil))
        }
        return Step(seconds: seconds, commands: c)
    }

    public static let steps: [Step] = [
        step(9, .working, [(.working, "recipe-api"), (.magenta, "weather-station"), (.violet, "docs")]),
        step(8, .rainbow, [(.working, "recipe-api"), (.magenta, "weather-station"), (.violet, "docs"), (.working, "trail-map")]),
        step(8, .needs, [(.needs, "recipe-api needs approval"), (.magenta, "weather-station"), (.violet, "docs")]),
        step(7, .blocked, [(.blocked, "docs: blocked on a question"), (.working, "recipe-api")]),
        step(7, .critical, [(.critical, "weather-station: build broken")]),
        step(5, .done, [(.done, "trail-map finished")]),
    ]

    public static let end: [Command] = [.clear(source: source)]
}
