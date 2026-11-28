import AppKit
import ApplicationServices
import GlowlineCore

struct BarProbe: Equatable {
    var menusEnd: Double
    var statusWidth: Double
    var exact: Bool
    var statusKnown: Bool

    static let unknown = BarProbe(menusEnd: 420, statusWidth: 520, exact: false, statusKnown: false)
}

struct ScreenProbe: Equatable {
    var occupied: [Span]
    var notch: Span?
    var barHidden: Bool
    var exact: Bool
}

final class MenuBarProbe {
    private(set) var current = BarProbe.unknown
    private var edge: NSStatusItem?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var timer: Timer?
    private var settle: DispatchWorkItem?
    private let queue = DispatchQueue(label: "glowline.menubar.probe", qos: .utility)
    private var busy = false
    private var ticks = 0
    private var statusStale = true
    private var again = false
    private var lastStatus: Double?
    var useAccessibility = false
    var onChange: (() -> Void)?

    static let edgeName = "GlowlineEdgeProbe"

    var trusted: Bool { AXIsProcessTrusted() }
    var exactActive: Bool { useAccessibility && trusted }

    func start() {
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            observers.append((ws, ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.changed() }))
        }
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append((ws, ws.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in self?.changed(status: true) }))
        }
        let nc = NotificationCenter.default
        observers.append((nc, nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.changed(status: true) }))
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in self?.slow() }
        refresh()
    }

    func stop() {
        observers.forEach { $0.0.removeObserver($0.1) }
        observers = []
        timer?.invalidate()
        timer = nil
        dropEdge()
    }

    private func changed(status: Bool = false) {
        if status { statusStale = true }
        refresh()
        settle?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refresh() }
        settle = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    private func slow() {
        ticks += 1
        statusStale = true
        if !exactActive && ticks % 15 == 0 { dropEdge() }
        refresh()
    }

    func refresh() {
        let front = NSWorkspace.shared.frontmostApplication
        let width = Double((NSScreen.main ?? NSScreen.screens.first)?.frame.width ?? 0)
        if exactActive {
            dropEdge()
            guard !busy else {
                again = true
                return
            }
            busy = true
            let pid = front?.processIdentifier
            let scan = statusStale || lastStatus == nil
            statusStale = false
            let pids = scan ? NSWorkspace.shared.runningApplications.map(\.processIdentifier) : []
            let origin = Double((NSScreen.main ?? NSScreen.screens.first)?.frame.minX ?? 0)
            var fallback = estimate(front, width: width, edge: false)
            let known = lastStatus
            queue.async { [weak self] in
                let menus = pid.flatMap { MenuBarProbe.menusEnd(pid: $0) }
                let status = scan ? MenuBarProbe.statusStart(pids: pids, origin: origin, width: width) : known
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.busy = false
                    if scan { self.lastStatus = status }
                    if let menus { fallback.menusEnd = menus - origin }
                    if let status { fallback.statusWidth = MenuEstimate.statusWidth(edgeX: status - origin, screenWidth: width, exact: true) }
                    fallback.exact = menus != nil
                    fallback.statusKnown = status != nil
                    self.publish(fallback)
                    if self.again {
                        self.again = false
                        self.refresh()
                    }
                }
            }
        } else {
            lastStatus = nil
            publish(estimate(front, width: width, edge: true))
        }
    }

    private func publish(_ next: BarProbe) {
        guard next != current else { return }
        current = next
        onChange?()
    }

    private func estimate(_ app: NSRunningApplication?, width: Double, edge useEdge: Bool) -> BarProbe {
        let font = NSFont.menuBarFont(ofSize: 0)
        let bold = NSFont.systemFont(ofSize: font.pointSize, weight: .bold)
        func w(_ s: String, _ f: NSFont) -> Double { Double((s as NSString).size(withAttributes: [.font: f]).width) }
        let found = MenuEstimate.titles(bundleID: app?.bundleIdentifier)
        let end = MenuEstimate.end(appNameWidth: w(app?.localizedName ?? "Application", bold), titleWidths: found.titles.map { w($0, font) }, known: found.known)
        var probe = BarProbe(menusEnd: end, statusWidth: BarProbe.unknown.statusWidth, exact: false, statusKnown: false)
        if useEdge, let x = edgeX(), width > 0 {
            probe.statusWidth = MenuEstimate.statusWidth(edgeX: x, screenWidth: width, exact: false)
            probe.statusKnown = true
        }
        return probe
    }

    private func edgeX() -> Double? {
        if edge == nil {
            UserDefaults.standard.removeObject(forKey: "NSStatusItem Preferred Position " + MenuBarProbe.edgeName)
            let item = NSStatusBar.system.statusItem(withLength: 1)
            item.autosaveName = MenuBarProbe.edgeName
            item.button?.title = ""
            item.button?.isEnabled = false
            edge = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.refresh() }
            return nil
        }
        guard let window = edge?.button?.window, let screen = window.screen, window.frame.width > 0 else { return nil }
        let x = Double(window.frame.minX - screen.frame.minX)
        return x > 0 ? x : nil
    }

    private func dropEdge() {
        if let edge { NSStatusBar.system.removeStatusItem(edge) }
        edge = nil
    }

    private static func frames(_ parent: AXUIElement) -> [CGRect] {
        var kids: CFTypeRef?
        guard AXUIElementCopyAttributeValue(parent, kAXChildrenAttribute as CFString, &kids) == .success, let list = kids as? [AXUIElement] else { return [] }
        return list.compactMap { el in
            var pos: CFTypeRef?
            var size: CFTypeRef?
            guard AXUIElementCopyAttributeValue(el, kAXPositionAttribute as CFString, &pos) == .success,
                  AXUIElementCopyAttributeValue(el, kAXSizeAttribute as CFString, &size) == .success,
                  let pos, let size, CFGetTypeID(pos) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
            var p = CGPoint.zero
            var z = CGSize.zero
            AXValueGetValue(pos as! AXValue, .cgPoint, &p)
            AXValueGetValue(size as! AXValue, .cgSize, &z)
            return z.width > 0 ? CGRect(origin: p, size: z) : nil
        }
    }

    private static func bar(_ pid: pid_t, _ attribute: String) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.25)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, attribute as CFString, &value) == .success, let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    static func menusEnd(pid: pid_t) -> Double? {
        guard let bar = bar(pid, kAXMenuBarAttribute) else { return nil }
        let all = frames(bar)
        guard !all.isEmpty else { return nil }
        return Double(all.map(\.maxX).max() ?? 0)
    }

    static func statusStart(pids: [pid_t], origin: Double, width: Double) -> Double? {
        var best: Double?
        for pid in pids {
            guard let bar = bar(pid, "AXExtrasMenuBar") else { continue }
            for f in frames(bar) where Double(f.minX) >= origin && Double(f.minX) <= origin + width && f.minY < 60 {
                best = Swift.min(best ?? Double(f.minX), Double(f.minX))
            }
        }
        return best
    }

    static func barHidden(on screen: NSScreen) -> Bool {
        guard let primary = NSScreen.screens.first else { return false }
        let top = Double(primary.frame.maxY - screen.frame.maxY)
        let left = Double(screen.frame.minX)
        let right = Double(screen.frame.maxX)
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]], !list.isEmpty else { return false }
        let level = Int(CGWindowLevelForKey(.mainMenuWindow))
        for w in list {
            guard (w[kCGWindowLayer as String] as? Int) == level, let b = w[kCGWindowBounds as String] as? [String: Any] else { continue }
            let x = (b["X"] as? Double) ?? 0
            let y = (b["Y"] as? Double) ?? 0
            let width = (b["Width"] as? Double) ?? 0
            let height = (b["Height"] as? Double) ?? 0
            if height > 0, height < 80, abs(y - top) < 2, x < right, x + width > left { return false }
        }
        return true
    }

    static func notch(on screen: NSScreen) -> Span? {
        guard screen.safeAreaInsets.top > 0, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea else { return nil }
        let a = Double(l.maxX - screen.frame.minX)
        let b = Double(r.minX - screen.frame.minX)
        return b > a ? Span(a, b) : nil
    }

    func probe(for screen: NSScreen) -> ScreenProbe {
        let width = Double(screen.frame.width)
        let hidden = MenuBarProbe.barHidden(on: screen)
        var occupied: [Span] = []
        if !hidden {
            occupied.append(Span(0, Swift.min(current.menusEnd, width * 0.7)))
            occupied.append(Span(width - Swift.min(current.statusWidth, width * 0.7), width))
        }
        return ScreenProbe(occupied: occupied, notch: MenuBarProbe.notch(on: screen), barHidden: hidden, exact: current.exact)
    }
}
