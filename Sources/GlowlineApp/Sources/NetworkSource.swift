import Darwin
import Foundation
import GlowlineCore
import Network

final class NetworkSource: BuiltInReadingSource {
    let sourceID = NetworkReading.source
    let title = "Network"
    let summary = "Online or offline, the kind of link, and whether a VPN or tunnel is up"
    let interval: TimeInterval = 10
    let defaultEnabled = false
    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    private var path: NWPath?

    init() {
        monitor.pathUpdateHandler = { [weak self] p in
            guard let self else { return }
            self.lock.lock()
            self.path = p
            self.lock.unlock()
        }
        monitor.start(queue: DispatchQueue(label: "glowline.network"))
    }

    deinit {
        monitor.cancel()
    }

    func read() -> [Reading] {
        lock.lock()
        let p = path ?? monitor.currentPath
        lock.unlock()
        let online = p.status == .satisfied
        let link = NetworkReading.link(online: online, wifi: p.usesInterfaceType(.wifi), wired: p.usesInterfaceType(.wiredEthernet),
                                       cellular: p.usesInterfaceType(.cellular), expensive: p.isExpensive)
        return NetworkReading.readings(NetworkState(online: online, link: link, tunnel: NetworkReading.tunnelUp(NetworkSource.interfaces())))
    }

    static func interfaces() -> [NetworkInterface] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }
        var seen: [String: NetworkInterface] = [:]
        var cur: UnsafeMutablePointer<ifaddrs>? = first
        while let c = cur {
            let name = String(cString: c.pointee.ifa_name)
            let up = c.pointee.ifa_flags & UInt32(IFF_UP) != 0 && c.pointee.ifa_flags & UInt32(IFF_RUNNING) != 0
            let v4 = c.pointee.ifa_addr?.pointee.sa_family == sa_family_t(AF_INET)
            var e = seen[name] ?? NetworkInterface(name: name, up: up, hasIPv4: false)
            e.up = e.up || up
            e.hasIPv4 = e.hasIPv4 || v4
            seen[name] = e
            cur = c.pointee.ifa_next
        }
        return Array(seen.values)
    }
}
