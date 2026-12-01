import Foundation

public struct ThemePreset: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let summary: String
    public let looks: Looks

    public init(id: String, name: String, summary: String, looks: Looks) {
        self.id = id
        self.name = name
        self.summary = summary
        self.looks = looks
    }
}

public enum Themes {
    private static func pills(style: String, entrance: Entrance, attention: (Kind) -> Attention,
                              border: (Kind) -> BorderMotion = { _ in .none },
                              icon: (Kind) -> IconMotion = { _ in .none }) -> [Kind: PillLook] {
        Dictionary(uniqueKeysWithValues: Kind.allCases.map {
            ($0, PillLook(style: style, attention: attention($0), entrance: entrance, border: border($0), icon: icon($0)))
        })
    }

    public static let cyberpunk = ThemePreset(
        id: "cyberpunk",
        name: "Cyberpunk",
        summary: "Vibrant neon comets, chase and rainbow strips with glowing outline pills",
        looks: Looks(
            strips: [
                .idle: StripLook(style: "none"),
                .wave: StripLook(style: "wave", colors: [Palette.cyan, Palette.magenta], speed: 1.1, intensity: 1.1, glow: 1.4),
                .done: StripLook(style: "burst", colors: [Palette.green, Palette.cyan], speed: 1.2, intensity: 1.2, glow: 1.5),
                .rainbow: StripLook(style: "rainbow", colors: Palette.neon, speed: 1.2, intensity: 1.2, glow: 1.4),
                .working: StripLook(style: "comets", colors: [Palette.cyan, Palette.magenta, Palette.violet], speed: 1.2, intensity: 1.2, glow: 1.5),
                .needs: StripLook(style: "chase", colors: [Palette.amber, Palette.magenta], speed: 1.2, intensity: 1.2, glow: 1.4),
                .blocked: StripLook(style: "glitch", colors: [Palette.red, Palette.cyan, Palette.magenta], speed: 1.1, intensity: 1.2, glow: 1.5),
                .critical: StripLook(style: "strobe", colors: [Palette.red, Palette.white, Palette.yellow], speed: 1.3, intensity: 1.3, glow: 1.6),
            ],
            pills: pills(style: "neon", entrance: .pop, attention: { kind in
                switch kind {
                case .working, .magenta, .violet: return .shimmer
                case .needs: return .pulse
                case .blocked: return .flash
                case .critical: return .alarm
                case .info, .done: return .none
                }
            }, border: { kind in
                switch kind {
                case .working, .magenta, .violet, .critical: return .orbit
                case .needs, .blocked: return .breathe
                case .info, .done: return .none
                }
            }, icon: { kind in
                switch kind {
                case .working, .needs: return .pulse
                case .done: return .bounce
                case .blocked, .critical: return .wiggle
                case .info, .magenta, .violet: return .none
                }
            })
        )
    )

    public static let macosNative = ThemePreset(
        id: "macos-native",
        name: "macOS Native",
        summary: "Calm translucent frosted pills with soft solid, wave and breath strips",
        looks: Looks(
            strips: [
                .idle: StripLook(style: "none"),
                .wave: StripLook(style: "wave", colors: [Palette.blue, Palette.cyan], speed: 0.7, intensity: 0.7, glow: 0.6),
                .done: StripLook(style: "solid", colors: [Palette.green], speed: 0.8, intensity: 0.7, glow: 0.6),
                .rainbow: StripLook(style: "aurora", colors: [Palette.blue, Palette.violet, Palette.cyan], speed: 0.7, intensity: 0.7, glow: 0.7),
                .working: StripLook(style: "solid", colors: [Palette.blue], speed: 0.8, intensity: 0.7, glow: 0.6),
                .needs: StripLook(style: "breath", colors: [Palette.amber], speed: 0.8, intensity: 0.8, glow: 0.7),
                .blocked: StripLook(style: "breath", colors: [Palette.red], speed: 0.9, intensity: 0.9, glow: 0.8),
                .critical: StripLook(style: "breath", colors: [Palette.red, Palette.orange], speed: 1.2, intensity: 1.0, glow: 1.0),
            ],
            pills: pills(style: "frosted", entrance: .fade, attention: { kind in
                switch kind {
                case .needs, .blocked: return .pulse
                case .critical: return .alarm
                case .info, .working, .done, .magenta, .violet: return .none
                }
            }, border: { kind in
                switch kind {
                case .working, .needs, .blocked: return .breathe
                case .info, .done, .critical, .magenta, .violet: return .none
                }
            })
        )
    )

    public static let aurora = ThemePreset(
        id: "aurora",
        name: "Aurora",
        summary: "Flowing aurora and plasma light ribbons paired with iridescent aurora pills",
        looks: Looks(
            strips: [
                .idle: StripLook(style: "none"),
                .wave: StripLook(style: "aurora", colors: [Palette.green, Palette.cyan, Palette.violet], speed: 0.9, intensity: 1.0, glow: 1.3),
                .done: StripLook(style: "sparkle", colors: [Palette.green, Palette.cyan, Palette.white], speed: 1.0, intensity: 1.0, glow: 1.2),
                .rainbow: StripLook(style: "plasma", colors: [Palette.magenta, Palette.violet, Palette.cyan, Palette.green], speed: 0.9, intensity: 1.0, glow: 1.3),
                .working: StripLook(style: "aurora", colors: [Palette.green, Palette.violet, Palette.cyan], speed: 1.0, intensity: 1.0, glow: 1.3),
                .needs: StripLook(style: "plasma", colors: [Palette.amber, Palette.magenta, Palette.violet], speed: 1.0, intensity: 1.1, glow: 1.3),
                .blocked: StripLook(style: "plasma", colors: [Palette.red, Palette.magenta, Palette.violet], speed: 1.1, intensity: 1.1, glow: 1.3),
                .critical: StripLook(style: "strobe", colors: [Palette.red, Palette.magenta, Palette.white], speed: 1.1, intensity: 1.2, glow: 1.4),
            ],
            pills: pills(style: "aurora", entrance: .slide, attention: { kind in
                switch kind {
                case .working, .magenta, .violet: return .shimmer
                case .needs: return .pulse
                case .critical: return .alarm
                case .info, .done, .blocked: return .none
                }
            }, border: { kind in
                switch kind {
                case .working, .magenta, .violet: return .shimmer
                case .needs, .blocked: return .breathe
                case .critical: return .rainbow
                case .info, .done: return .none
                }
            }, icon: { kind in
                switch kind {
                case .working, .needs: return .pulse
                case .done: return .bounce
                case .info, .blocked, .critical, .magenta, .violet: return .none
                }
            })
        )
    )

    public static let minimal = ThemePreset(
        id: "minimal",
        name: "Minimal",
        summary: "Clean hairline solid and breath strips with borderless minimal pills",
        looks: Looks(
            strips: [
                .idle: StripLook(style: "none"),
                .wave: StripLook(style: "solid", colors: [Palette.white], speed: 0.6, intensity: 0.6, thickness: 0, glow: 0.2),
                .done: StripLook(style: "solid", colors: [Palette.green], speed: 0.7, intensity: 0.7, thickness: 0, glow: 0.3),
                .rainbow: StripLook(style: "solid", colors: [Palette.cyan], speed: 0.6, intensity: 0.6, thickness: 0, glow: 0.3),
                .working: StripLook(style: "breath", colors: [Palette.white], speed: 0.7, intensity: 0.6, thickness: 0, glow: 0.3),
                .needs: StripLook(style: "breath", colors: [Palette.amber], speed: 0.8, intensity: 0.8, thickness: 0, glow: 0.4),
                .blocked: StripLook(style: "breath", colors: [Palette.red], speed: 0.9, intensity: 0.9, thickness: 0, glow: 0.5),
                .critical: StripLook(style: "strobe", colors: [Palette.red, Palette.white], speed: 1.0, intensity: 1.0, thickness: 0, glow: 0.6),
            ],
            pills: pills(style: "minimal", entrance: .fade) { kind in
                switch kind {
                case .needs, .blocked: return .pulse
                case .critical: return .alarm
                case .info, .working, .done, .magenta, .violet: return .none
                }
            }
        )
    )

    public static let terminal = ThemePreset(
        id: "terminal",
        name: "Terminal",
        summary: "Green, amber and red retro strips with bracketed terminal pills",
        looks: Looks(
            strips: [
                .idle: StripLook(style: "none"),
                .wave: StripLook(style: "scanner", colors: [Palette.green], speed: 0.9, intensity: 0.9, glow: 0.8),
                .done: StripLook(style: "burst", colors: [Palette.green], speed: 1.0, intensity: 1.0, glow: 0.9),
                .rainbow: StripLook(style: "equalizer", colors: [Palette.green, Palette.amber], speed: 1.0, intensity: 0.9, glow: 0.8),
                .working: StripLook(style: "progress", colors: [Palette.green], speed: 1.0, intensity: 0.9, glow: 0.8),
                .needs: StripLook(style: "chase", colors: [Palette.amber, Palette.green], speed: 1.0, intensity: 1.0, glow: 0.9),
                .blocked: StripLook(style: "breath", colors: [Palette.red], speed: 1.0, intensity: 1.0, glow: 1.0),
                .critical: StripLook(style: "strobe", colors: [Palette.red, Palette.amber], speed: 1.1, intensity: 1.1, glow: 1.1),
            ],
            pills: pills(style: "terminal", entrance: .slide) { kind in
                switch kind {
                case .working, .magenta, .violet: return .shimmer
                case .needs: return .pulse
                case .blocked: return .flash
                case .critical: return .alarm
                case .info, .done: return .none
                }
            }
        )
    )

    public static let focusZen = ThemePreset(
        id: "focus-zen",
        name: "Focus Zen",
        summary: "Ultra-calm low-intensity wave and breath strips with glass pills",
        looks: Looks(
            strips: [
                .idle: StripLook(style: "none"),
                .wave: StripLook(style: "wave", colors: [Palette.cyan], speed: 0.4, intensity: 0.4, glow: 0.3),
                .done: StripLook(style: "breath", colors: [Palette.green], speed: 0.5, intensity: 0.5, glow: 0.4),
                .rainbow: StripLook(style: "wave", colors: [Palette.blue, Palette.cyan], speed: 0.4, intensity: 0.4, glow: 0.3),
                .working: StripLook(style: "wave", colors: [Palette.blue], speed: 0.45, intensity: 0.4, glow: 0.3),
                .needs: StripLook(style: "breath", colors: [Palette.amber], speed: 0.5, intensity: 0.5, glow: 0.4),
                .blocked: StripLook(style: "breath", colors: [Palette.red], speed: 0.6, intensity: 0.6, glow: 0.5),
                .critical: StripLook(style: "breath", colors: [Palette.red, Palette.amber], speed: 0.8, intensity: 0.8, glow: 0.7),
            ],
            pills: pills(style: "glass", entrance: .fade) { kind in
                switch kind {
                case .needs, .critical: return .pulse
                case .info, .working, .done, .blocked, .magenta, .violet: return .none
                }
            }
        )
    )

    public static let all: [ThemePreset] = [
        cyberpunk,
        macosNative,
        aurora,
        minimal,
        terminal,
        focusZen,
    ]

    public static func find(_ id: String) -> ThemePreset? {
        let key = id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return all.first { $0.id == key }
    }

    public static func matching(_ looks: Looks) -> ThemePreset? {
        all.first { $0.looks == looks }
    }
}
