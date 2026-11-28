import AppIntents
import Foundation
import GlowlineHealthKit

enum PillStyle: String, AppEnum {
    case info
    case working
    case needs
    case blocked
    case critical
    case done

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Style"
    static let caseDisplayRepresentations: [PillStyle: DisplayRepresentation] = [
        .info: "Info",
        .working: "Working",
        .needs: "Needs you",
        .blocked: "Blocked",
        .critical: "Critical",
        .done: "Done"
    ]
}

enum SendFailure: Error, CustomLocalizedStringResourceConvertible {
    case notConfigured
    case empty

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notConfigured: return "This build of Glowline has no iCloud container."
        case .empty: return "There is no text to send."
        }
    }
}

struct SendToGlowlineIntent: AppIntent {
    static let title: LocalizedStringResource = "Send to Glowline"
    static let description = IntentDescription("Shows a short message on the Glowline bar on your Mac.")
    static let openAppWhenRun = false

    @Parameter(title: "Text")
    var text: String

    @Parameter(title: "Style", default: .info)
    var style: PillStyle

    @Parameter(title: "Seconds to show", inclusiveRange: (1, 3600))
    var seconds: Int?

    static var parameterSummary: some ParameterSummary {
        Summary("Send \(\.$text) to Glowline") {
            \.$style
            \.$seconds
        }
    }

    func perform() async throws -> some IntentResult {
        guard let containerID = GlowlineCloud.containerID() else { throw SendFailure.notConfigured }
        let message = PhoneMessage(text: text, kind: MessageKind(rawValue: style.rawValue) ?? .info, seconds: seconds, createdAt: Date())
        guard !message.text.isEmpty else { throw SendFailure.empty }
        try await CloudMessageStore(containerID: containerID).send(message)
        return .result()
    }
}

struct SyncGlowlineIntent: AppIntent {
    static let title: LocalizedStringResource = "Sync Glowline"
    static let description = IntentDescription("Reads today's numbers and this iPhone's battery now and sends them to your Mac.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult {
        await AppModel.shared.sync()
        return .result()
    }
}

enum WaterFailure: Error, CustomLocalizedStringResourceConvertible {
    case notSaved

    var localizedStringResource: LocalizedStringResource {
        "Water could not be saved to Health. Open Glowline once and allow it to write water."
    }
}

struct LogWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "Log Water"
    static let description = IntentDescription("Saves a drink of water to Health and updates the Glowline bar on your Mac.")
    static let openAppWhenRun = false

    @Parameter(title: "Milliliters", default: 250, inclusiveRange: (1, 5000))
    var milliliters: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$milliliters) ml of water")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard await AppModel.shared.log(milliliters: Double(milliliters)) else { throw WaterFailure.notSaved }
        return .result()
    }
}

struct GlowlineShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SendToGlowlineIntent(),
            phrases: ["Send to \(.applicationName)"],
            shortTitle: "Send to Glowline",
            systemImageName: "paperplane"
        )
        AppShortcut(
            intent: LogWaterIntent(),
            phrases: ["Log water with \(.applicationName)"],
            shortTitle: "Log Water",
            systemImageName: "drop"
        )
        AppShortcut(
            intent: SyncGlowlineIntent(),
            phrases: ["Sync \(.applicationName)"],
            shortTitle: "Sync Glowline",
            systemImageName: "arrow.triangle.2.circlepath"
        )
    }
}
