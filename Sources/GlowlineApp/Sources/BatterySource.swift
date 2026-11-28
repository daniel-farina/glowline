import Foundation
import GlowlineCore
import IOKit
import IOKit.ps

final class BatterySource: BuiltInReadingSource {
    let sourceID = BatteryReading.source
    let title = "Battery"
    let summary = "Mac battery level and charging, plus Apple keyboard, mouse and trackpad levels"
    let interval: TimeInterval = 60
    let defaultEnabled = false

    func read() -> [Reading] {
        var out: [Reading] = []
        if let s = BatterySource.internalBattery() { out.append(BatteryReading.reading(s)) }
        out += BatteryReading.readings(BatterySource.accessories())
        return out
    }

    static func internalBattery() -> BatteryState? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for item in list {
            guard let d = IOPSGetPowerSourceDescription(info, item)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let cur = d[kIOPSCurrentCapacityKey] as? Int,
                  let cap = d[kIOPSMaxCapacityKey] as? Int,
                  let pct = BatteryReading.percent(current: cur, capacity: cap) else { continue }
            let plugged = d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let charging = d[kIOPSIsChargingKey] as? Bool ?? false
            return BatteryState(percent: pct, charging: charging, plugged: plugged)
        }
        return nil
    }

    static func accessories() -> [AccessoryBattery] {
        var out: [AccessoryBattery] = []
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("AppleDeviceManagementHIDEventService"), &it) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(it) }
        while case let s = IOIteratorNext(it), s != 0 {
            defer { IOObjectRelease(s) }
            guard let pct = IORegistryEntryCreateCFProperty(s, "BatteryPercent" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Int,
                  (0...100).contains(pct) else { continue }
            let product = IORegistryEntryCreateCFProperty(s, "Product" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String ?? ""
            out.append(AccessoryBattery(sort: AccessoryBattery.sort(product: product), percent: pct))
        }
        return out.sorted { $0.sort.rawValue < $1.sort.rawValue }
    }
}
