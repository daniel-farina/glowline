import Foundation
import GlowlineCore

func builtInReadingSources(defaults: UserDefaults) -> [BuiltInReadingSource] {
    [
        BatterySource(),
        SystemSource(),
        NetworkSource(),
        FocusTimerSource(defaults: defaults),
        ClockSource(defaults: defaults),
        WeatherSource(defaults: defaults),
    ]
}
