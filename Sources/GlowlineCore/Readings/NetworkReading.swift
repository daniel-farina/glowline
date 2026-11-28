import Foundation

public struct NetworkInterface: Equatable, Sendable {
    public var name: String
    public var up: Bool
    public var hasIPv4: Bool

    public init(name: String, up: Bool, hasIPv4: Bool) {
        self.name = name
        self.up = up
        self.hasIPv4 = hasIPv4
    }
}

public struct NetworkState: Equatable, Sendable {
    public enum Link: String, Sendable {
        case wifi, wired, hotspot, cellular, other, none
    }

    public var online: Bool
    public var link: Link
    public var tunnel: Bool

    public init(online: Bool, link: Link, tunnel: Bool) {
        self.online = online
        self.link = link
        self.tunnel = tunnel
    }
}

public enum NetworkReading {
    public static let source = "network"
    static let tunnelPrefixes = ["utun", "ipsec", "ppp", "tun", "tap", "wg"]

    public static func link(online: Bool, wifi: Bool, wired: Bool, cellular: Bool, expensive: Bool) -> NetworkState.Link {
        guard online else { return .none }
        if wired { return .wired }
        if wifi { return expensive ? .hotspot : .wifi }
        if cellular { return .cellular }
        return .other
    }

    public static func tunnelUp(_ interfaces: [NetworkInterface]) -> Bool {
        interfaces.contains { i in
            i.up && i.hasIPv4 && tunnelPrefixes.contains { i.name.hasPrefix($0) }
        }
    }

    public static func readings(_ s: NetworkState) -> [Reading] {
        let text: String
        let icon: String
        switch s.link {
        case .none: text = "OFFLINE"; icon = "🚫"
        case .wifi: text = "WI-FI"; icon = "📶"
        case .wired: text = "WIRED"; icon = "🔌"
        case .hotspot: text = "HOTSPOT"; icon = "📱"
        case .cellular: text = "CELLULAR"; icon = "📱"
        case .other: text = "ONLINE"; icon = "🌐"
        }
        return [
            Reading(id: "online", label: "NET", value: s.online ? 1 : 0, text: text, icon: icon),
            Reading(id: "vpn", label: "VPN", value: s.tunnel ? 1 : 0, text: s.tunnel ? "ON" : "OFF", icon: s.tunnel ? "🔒" : "🔓"),
        ]
    }
}
