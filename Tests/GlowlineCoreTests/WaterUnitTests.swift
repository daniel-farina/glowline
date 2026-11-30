import XCTest
@testable import GlowlineCore

final class WaterUnitTests: XCTestCase {
    override func tearDown() {
        WaterUnit.current = .auto
    }

    func testAutoFollowsTheLocale() {
        WaterUnit.current = .auto
        XCTAssertEqual(WaterUnit.auto.resolved(Locale(identifier: "en_US")), .us)
        XCTAssertEqual(WaterUnit.auto.resolved(Locale(identifier: "de_DE")), .metric)
    }

    func testChoiceOverridesTheLocale() {
        WaterUnit.current = .metric
        XCTAssertEqual(WaterAmount.short(500, locale: WaterUnit.locale(Locale(identifier: "en_US"))), "0.5 L")
        WaterUnit.current = .us
        XCTAssertEqual(WaterAmount.short(8 * WaterAmount.ounce, locale: WaterUnit.locale(Locale(identifier: "de_DE"))), "8 oz")
    }

    func testFlipAndStorage() {
        WaterUnit.current = .us
        XCTAssertEqual(WaterUnit.current.flipped, .metric)
        let d = UserDefaults(suiteName: "glowline.test.waterunit")!
        d.set("metric", forKey: WaterUnit.key)
        WaterUnit.load(d)
        XCTAssertEqual(WaterUnit.current, .metric)
        d.removePersistentDomain(forName: "glowline.test.waterunit")
    }
}
