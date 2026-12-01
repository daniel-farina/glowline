import Foundation
import GlowlineCore

func stylesText() -> String {
    func rows(_ list: [StyleInfo]) -> String {
        let width = (list.map(\.id.count).max() ?? 0) + 2
        return list.map { "  " + $0.id.padding(toLength: width, withPad: " ", startingAt: 0) + $0.summary }.joined(separator: "\n")
    }
    return """
    Strip styles:
    \(rows(StripStyles.all))

    Pill styles:
    \(rows(PillStyles.all))

    Pill attention: \(Attention.allCases.map(\.rawValue).joined(separator: ", "))
    Pill entrance: \(Entrance.allCases.map(\.rawValue).joined(separator: ", "))
    Pill border: \(BorderMotion.allCases.map(\.rawValue).joined(separator: ", "))
    Pill icon: \(IconMotion.allCases.map(\.rawValue).joined(separator: ", "))

    Your choices are stored in \(Looks.path)
    """
}
