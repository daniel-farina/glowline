import AppKit
import GlowlineCore

final class Settings {
    let d = Bundle.main.bundleIdentifier == "com.glowline.app" ? UserDefaults.standard : (UserDefaults(suiteName: "com.glowline.app") ?? .standard)

    init() {
        d.register(defaults: ["thickness": 1, "sittingEnabled": true, "followSystemMotion": true, "sitMinutes": 60, "breakMinutes": 5])
    }

    var paused: Bool {
        get { d.bool(forKey: "paused") }
        set { d.set(newValue, forKey: "paused") }
    }
    var reducedMotion: Bool {
        get { d.bool(forKey: "reducedMotion") }
        set { d.set(newValue, forKey: "reducedMotion") }
    }
    var followSystemMotion: Bool {
        get { d.bool(forKey: "followSystemMotion") }
        set { d.set(newValue, forKey: "followSystemMotion") }
    }
    var thickness: Int {
        get { d.integer(forKey: "thickness") == 2 ? 2 : 1 }
        set { d.set(newValue, forKey: "thickness") }
    }
    var sittingEnabled: Bool {
        get { d.bool(forKey: "sittingEnabled") }
        set { d.set(newValue, forKey: "sittingEnabled") }
    }
    var sitSeconds: Double {
        if let s = ProcessInfo.processInfo.environment["GLOWLINE_SIT_SECONDS"].flatMap(Double.init), s > 0 { return s }
        return max(1, d.double(forKey: "sitMinutes")) * 60
    }
    var breakSeconds: Double {
        if let s = ProcessInfo.processInfo.environment["GLOWLINE_BREAK_SECONDS"].flatMap(Double.init), s > 0 { return s }
        return max(1, d.double(forKey: "breakMinutes")) * 60
    }
}

final class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let settings = Settings()
    let store = Store()
    var bars: [Bar] = []
    var server: Server?
    var item: NSStatusItem?
    var drawn: String?
    var tracker = SittingTracker(threshold: 3600, breakLength: 300)
    var demoRun = 0
    var signals: [DispatchSourceSignal] = []

    var reduced: Bool {
        settings.reducedMotion || (settings.followSystemMotion && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        let path = Paths.socket
        if UnixSocket.request(path, [Command.status.line]) != nil {
            FileHandle.standardError.write(Data("Glowline is already running\n".utf8))
            exit(0)
        }
        let s = Server(path: path) { [weak self] line in self?.handle(line) }
        guard s.start() else {
            FileHandle.standardError.write(Data("cannot listen on \(path)\n".utf8))
            exit(1)
        }
        server = s
        for sig in [SIGTERM, SIGINT] {
            signal(sig, SIG_IGN)
            let src = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            src.setEventHandler { NSApp.terminate(nil) }
            src.resume()
            signals.append(src)
        }
        tracker = SittingTracker(threshold: settings.sitSeconds, breakLength: settings.breakSeconds)
        build()
        menu()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.build() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.render() }
        Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.store.expire(now: Date()) { self.render() }
        }
        let every = min(5, max(1, settings.sitSeconds / 10))
        Timer.scheduledTimer(withTimeInterval: every, repeats: true) { [weak self] _ in self?.sitting() }
    }

    func applicationWillTerminate(_ n: Notification) {
        server?.stop()
    }

    func build() {
        bars.forEach { $0.window.close() }
        bars = NSScreen.screens.map { Bar(screen: $0) }
        drawn = nil
        render()
    }

    func render() {
        let snap = store.snapshot()
        let r = reduced
        let paused = settings.paused
        let key = "\(snap.effect.rawValue)|\(snap.burst)|\(r)|\(settings.thickness)"
        for b in bars {
            b.setHidden(paused)
            if key != drawn { b.strip(snap.effect, reduced: r, extra: CGFloat(settings.thickness - 1)) }
            b.pills(snap.pills, reduced: r)
        }
        drawn = key
    }

    func handle(_ line: String) -> String? {
        do {
            let c = try Command.parse(line)
            if c == .status {
                var o = store.status()
                o["paused"] = settings.paused
                o["reducedMotion"] = reduced
                o["thickness"] = settings.thickness
                return encode(o)
            }
            store.apply(c, now: Date())
            render()
            return nil
        } catch {
            return encode(["ok": false, "error": "\(error)"])
        }
    }

    func sitting() {
        let source = "sitting"
        guard settings.sittingEnabled else {
            store.apply(.clear(source: source), now: Date())
            return render()
        }
        let any = CGEventType(rawValue: UInt32.max) ?? .null
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any)
        let now = Date()
        if let sat = tracker.tick(idle: idle, now: now) {
            store.apply(.strip(source: source, effect: .wave, ttl: nil), now: now)
            store.apply(.pill(source: source, id: "move", kind: .needs, text: SittingTracker.label(sat), zone: .left, ttl: nil, open: nil), now: now)
        } else {
            store.apply(.clear(source: source), now: now)
        }
        render()
    }

    func demo() {
        demoRun += 1
        let run = demoRun
        var at = 0.0
        for step in Demo.steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { [weak self] in
                guard let self, self.demoRun == run else { return }
                step.commands.forEach { self.store.apply($0, now: Date()) }
                self.render()
            }
            at += step.seconds
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + at) { [weak self] in
            guard let self, self.demoRun == run else { return }
            Demo.end.forEach { self.store.apply($0, now: Date()) }
            self.render()
        }
    }

    func menu() {
        let it = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let img = NSImage(systemSymbolName: "lightspectrum.horizontal", accessibilityDescription: "Glowline")
            ?? NSImage(systemSymbolName: "sparkle", accessibilityDescription: "Glowline") {
            it.button?.image = img
        } else {
            it.button?.title = "GL"
        }
        let m = NSMenu()
        m.delegate = self
        it.menu = m
        item = it
        menuNeedsUpdate(m)
    }

    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        func add(_ title: String, _ action: Selector, on: Bool = false, tag: Int = 0) {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: "")
            i.target = self
            i.state = on ? .on : .off
            i.tag = tag
            m.addItem(i)
        }
        add("Pause", #selector(togglePause), on: settings.paused)
        add("Reduced motion", #selector(toggleReduced), on: settings.reducedMotion)
        add("Follow system Reduce Motion", #selector(toggleFollow), on: settings.followSystemMotion)
        add("Sitting reminder", #selector(toggleSitting), on: settings.sittingEnabled)
        m.addItem(.separator())
        add("Strip thickness 1", #selector(setThickness(_:)), on: settings.thickness == 1, tag: 1)
        add("Strip thickness 2", #selector(setThickness(_:)), on: settings.thickness == 2, tag: 2)
        m.addItem(.separator())
        add("Run demo", #selector(runDemo))
        m.addItem(.separator())
        add("Quit Glowline", #selector(quit))
    }

    @objc func togglePause() {
        settings.paused.toggle()
        render()
    }

    @objc func toggleReduced() {
        settings.reducedMotion.toggle()
        render()
    }

    @objc func toggleFollow() {
        settings.followSystemMotion.toggle()
        render()
    }

    @objc func toggleSitting() {
        settings.sittingEnabled.toggle()
        sitting()
    }

    @objc func setThickness(_ sender: NSMenuItem) {
        settings.thickness = sender.tag
        render()
    }

    @objc func runDemo() { demo() }

    @objc func quit() { NSApp.terminate(nil) }
}
