import XCTest
@testable import GlowlineCore

final class PowerFeaturesTests: XCTestCase {
    func testPluginDirectiveParsingAndClamping() {
        let script = """
        #!/usr/bin/env bash
        # glowline-name: weather-local
        # glowline-interval: 45
        # glowline-zone: right
        echo "OK"
        """
        let spec = PluginSpec.parse(header: script, path: "/tmp/my-script.sh")
        XCTAssertEqual(spec.name, "weather-local")
        XCTAssertEqual(spec.source, "plugin.weather-local")
        XCTAssertEqual(spec.interval, 45)
        XCTAssertEqual(spec.zone, .right)

        let tooFast = PluginSpec.parse(header: "#!/bin/sh\n# glowline-interval: 1\n", path: "/tmp/fast.sh")
        XCTAssertEqual(tooFast.interval, 5)
        XCTAssertEqual(tooFast.name, "fast")
        XCTAssertEqual(tooFast.zone, .center)

        let tooSlow = PluginSpec.parse(header: "#!/bin/sh\n# glowline-interval: 99999\n# glowline-zone: left\n", path: "/tmp/slow.sh")
        XCTAssertEqual(tooSlow.interval, 3600)
        XCTAssertEqual(tooSlow.zone, .left)

        let lateLines = Array(repeating: "# filler", count: 12).joined(separator: "\n") + "\n# glowline-interval: 90\n# glowline-zone: left\n"
        let late = PluginSpec.parse(header: lateLines, path: "/tmp/late.sh")
        XCTAssertEqual(late.interval, PluginSpec.defaultInterval)
        XCTAssertEqual(late.zone, PluginSpec.defaultZone)

        let badZone = PluginSpec.parse(header: "# glowline-zone: diagonal\n# glowline-interval: nope\n", path: "/tmp/bad.sh")
        XCTAssertEqual(badZone.zone, .center)
        XCTAssertEqual(badZone.interval, 30)
    }

    func testPluginDiscoveryFindsOnlyExecutableFiles() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("glowline-plugins-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let execScript = dir.appendingPathComponent("uptime.sh")
        try "#!/bin/sh\n# glowline-name: load\n# glowline-interval: 20\n# glowline-zone: right\necho 1.0\n".write(to: execScript, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: execScript.path)

        let nonExec = dir.appendingPathComponent("readme.txt")
        try "not executable".write(to: nonExec, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: nonExec.path)

        let hidden = dir.appendingPathComponent(".hidden.sh")
        try "#!/bin/sh\necho hi\n".write(to: hidden, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hidden.path)

        let sub = dir.appendingPathComponent("subdir")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)

        let found = PluginSpec.discover(in: dir.path)
        XCTAssertEqual(found.count, 1)
        XCTAssertEqual(found[0].name, "load")
        XCTAssertEqual(found[0].interval, 20)
        XCTAssertEqual(found[0].zone, .right)
    }

    func testPluginOutputParsesJsonAndPlainTextFallback() {
        let stdout = """

        {"op":"pill","source":"plugin.ci","id":"build","kind":"working","text":"CI RUNNING","zone":"center"}
        plain status line
        {"op":"strip","source":"plugin.ci","effect":"wave","ttl":5}
           
        """
        let commands = PluginOutput.parse(stdout, pluginName: "ci", defaultZone: .left)
        XCTAssertEqual(commands.count, 3)
        XCTAssertEqual(commands[0], .pill(source: "plugin.ci", id: "build", kind: .working, text: "CI RUNNING", zone: .center, ttl: nil, open: nil))
        XCTAssertEqual(commands[1], .pill(source: "plugin.ci", id: "ci", kind: .info, text: "plain status line", zone: .left, ttl: nil, open: nil))
        XCTAssertEqual(commands[2], .strip(source: "plugin.ci", effect: .wave, ttl: 5))

        XCTAssertTrue(PluginOutput.parse("   \n\n  ", pluginName: "empty", defaultZone: .right).isEmpty)
    }

    func testAllSixThemesAreValidAndRoundTrip() {
        let expectedIDs = ["cyberpunk", "macos-native", "aurora", "minimal", "terminal", "focus-zen"]
        XCTAssertEqual(Themes.all.map(\.id), expectedIDs)

        for theme in Themes.all {
            XCTAssertEqual(Themes.find(theme.id), theme)
            XCTAssertEqual(Themes.matching(theme.looks)?.id, theme.id)
            for effect in Effect.allCases {
                let look = theme.looks.strip(effect)
                XCTAssertTrue(StripStyles.known(look.style), "\(theme.id) unknown strip style \(look.style)")
                XCTAssertEqual(HexColor.clean(look.colors), look.colors, "\(theme.id) non-canonical color in \(effect)")
            }
            for kind in Kind.allCases {
                let look = theme.looks.pill(kind)
                XCTAssertTrue(PillStyles.known(look.style), "\(theme.id) unknown pill style \(look.style)")
            }
            let parsed = Looks.parse(theme.looks.data)
            XCTAssertTrue(parsed.problems.isEmpty, "\(theme.id) had problems: \(parsed.problems)")
            XCTAssertEqual(parsed.looks, theme.looks, "\(theme.id) failed round-trip")
        }
        XCTAssertNil(Themes.find("nonexistent"))
    }

    func testProfileRoundTripAndSanitization() throws {
        var rules = RuleSet(
            sources: ["network": SourcePrefs(enabled: true, zone: .right)],
            rules: [RuleSet.templates[0], RuleSet.templates[2]],
            quietHours: QuietHours(enabled: true, start: "23:00", end: "07:00"),
            pills: [PillPrefs(source: "network", id: "vpn", enabled: true, zone: .right, mutedUntil: 1_900_000_000)],
            goals: ["steps": 10000]
        )
        let layout = LayoutSettings(compact: .always, dropBelow: true, useAccessibility: true, margin: 12, gap: 8, left: .afterMenus, displays: .primary)
        let dirtyAnim = Data(#"{"strips":{"working":{"style":"aurora"}},"email":"removed@example.com","token":"secret-value"}"#.utf8)
        let profile = GlowlineProfile(name: "Desk Setup", rules: rules, animations: dirtyAnim, layout: layout)

        let encoded = profile.json()
        let encodedString = String(decoding: encoded, as: UTF8.self)
        XCTAssertFalse(encodedString.contains("removed@example.com"))
        XCTAssertFalse(encodedString.contains("secret-value"))
        XCTAssertFalse(encodedString.contains("mutedUntil"))

        let decoded = try GlowlineProfile.parse(encoded)
        XCTAssertEqual(decoded.version, GlowlineProfile.currentVersion)
        XCTAssertEqual(decoded.name, "Desk Setup")
        XCTAssertNil(decoded.rules.pills.first?.mutedUntil)
        XCTAssertFalse(decoded.layout.useAccessibility)
        XCTAssertEqual(decoded.layout.displays, .primary)
        XCTAssertEqual(decoded.layout.compact, .always)
        XCTAssertEqual(decoded.rules.rules.count, 2)

        rules.pills[0].mutedUntil = nil
        let cleanLayout = LayoutSettings(compact: .always, dropBelow: true, useAccessibility: false, margin: 12, gap: 8, left: .afterMenus, displays: .primary)
        let cleanProfile = GlowlineProfile(name: "Clean", rules: rules, animations: Themes.aurora.looks.data, layout: cleanLayout)
        let roundTripped = try GlowlineProfile.parse(cleanProfile.json())
        XCTAssertEqual(roundTripped, cleanProfile)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("glowline-profile-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let rulesPath = dir.appendingPathComponent("rules.json").path
        let animPath = dir.appendingPathComponent("animations.json").path
        let layoutPath = dir.appendingPathComponent("layout.json").path
        try cleanProfile.apply(rulesPath: rulesPath, animationsPath: animPath, layoutPath: layoutPath)
        let captured = GlowlineProfile.capture(name: "Clean", rulesPath: rulesPath, animationsPath: animPath, layoutPath: layoutPath)
        XCTAssertEqual(captured, cleanProfile)

        XCTAssertThrowsError(try GlowlineProfile.parse(Data(#"{"version":99}"#.utf8)))
    }

    func testRuleTemplatesAreValidAndMatchExpectedMetrics() {
        XCTAssertEqual(RuleSet.templates.count, 6)
        let set = RuleSet(rules: RuleSet.templates)
        XCTAssertTrue(set.problems.isEmpty, "Unexpected template problems: \(set.problems)")

        let engine = Engine(set)
        let vpnMatch = engine.matches(Facts(source: "network", kind: "info", metric: "vpn", state: "OFF"))
        XCTAssertEqual(vpnMatch.first?.name, "VPN disconnected alert")
        XCTAssertEqual(vpnMatch.first?.setKind, .needs)
        XCTAssertEqual(vpnMatch.first?.setMark, "exclamationmark.triangle.fill")

        let offlineMatch = engine.matches(Facts(source: "network", kind: "info", metric: "online", state: "OFFLINE"))
        XCTAssertEqual(offlineMatch.first?.name, "Network offline alert")
        XCTAssertEqual(offlineMatch.first?.action, .escalate)
        XCTAssertEqual(offlineMatch.first?.effect, .blocked)
        XCTAssertEqual(offlineMatch.first?.seconds, 8)

        let cpuMatch = engine.matches(Facts(source: "system", kind: "info", metric: "cpu", value: 92))
        XCTAssertEqual(cpuMatch.first?.name, "High CPU warning")

        let batteryMatch = engine.matches(Facts(source: "battery", kind: "info", metric: "battery", value: 15))
        XCTAssertEqual(batteryMatch.first?.name, "Low battery alert")
        XCTAssertEqual(batteryMatch.first?.action, .escalate)

        let thermalMatch = engine.matches(Facts(source: "system", kind: "info", metric: "thermal", state: "SERIOUS"))
        XCTAssertEqual(thermalMatch.first?.name, "Thermal throttling warning")
        XCTAssertEqual(thermalMatch.first?.setKind, .blocked)

        let pressureMatch = engine.matches(Facts(source: "system", kind: "info", metric: "pressure", state: "WARNING"))
        XCTAssertEqual(pressureMatch.first?.name, "Memory pressure warning")
        XCTAssertEqual(pressureMatch.first?.setKind, .needs)
    }

    func testDisplayTargetBackwardCompatibleDecode() throws {
        let legacy = try JSONDecoder().decode(LayoutSettings.self, from: Data(#"{"compact":"auto","margin":12}"#.utf8))
        XCTAssertEqual(legacy.displays, .all)

        let invalid = try JSONDecoder().decode(LayoutSettings.self, from: Data(#"{"displays":"projector"}"#.utf8))
        XCTAssertEqual(invalid.displays, .all)

        for target in DisplayTarget.allCases {
            let s = LayoutSettings(displays: target)
            let data = try JSONEncoder().encode(s)
            let back = try JSONDecoder().decode(LayoutSettings.self, from: data)
            XCTAssertEqual(back.displays, target)
            XCTAssertEqual(back, s)
        }
    }
}
