import AppKit
import GlowlineCore
import GlowlineHealthKit
import GlowlineHealthReceiver

final class Settings {
    let d: UserDefaults = {
        if let suite = ProcessInfo.processInfo.environment["GLOWLINE_DEFAULTS"], !suite.isEmpty, let d = UserDefaults(suiteName: suite) { return d }
        return Bundle.main.bundleIdentifier == "com.glowline.app" ? UserDefaults.standard : (UserDefaults(suiteName: "com.glowline.app") ?? .standard)
    }()

    init() {
        d.register(defaults: ["thickness": 1, "sittingEnabled": true, "followSystemMotion": true, "sitMinutes": 60, "breakMinutes": 5, "pillsClickable": true])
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
    var calendarEnabled: Bool {
        get { d.bool(forKey: "calendarEnabled") }
        set { d.set(newValue, forKey: "calendarEnabled") }
    }
    var healthEnabled: Bool {
        get { d.bool(forKey: "healthEnabled") }
        set { d.set(newValue, forKey: "healthEnabled") }
    }
    var pluginsEnabled: Bool {
        get { d.bool(forKey: "pluginsEnabled") }
        set { d.set(newValue, forKey: "pluginsEnabled") }
    }
    var clickable: Bool {
        get { d.bool(forKey: "pillsClickable") }
        set { d.set(newValue, forKey: "pillsClickable") }
    }
    var knownSources: [String] {
        get { d.stringArray(forKey: "knownSources") ?? [] }
        set { d.set(newValue, forKey: "knownSources") }
    }
    var knownPills: [[String: String]] {
        get { (d.array(forKey: "knownPills") as? [[String: String]]) ?? [] }
        set { d.set(newValue, forKey: "knownPills") }
    }
    func readingOn(_ id: String, fallback: Bool) -> Bool {
        d.object(forKey: "source." + id) == nil ? fallback : d.bool(forKey: "source." + id)
    }
    func setReadingOn(_ id: String, _ on: Bool) {
        d.set(on, forKey: "source." + id)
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

struct KnownPill: Equatable {
    var source: String
    var id: String
    var label: String
    var zone: Zone
    var measured: Bool
}

struct PillRow: Identifiable, Equatable {
    let source: String
    let id: String
    let label: String
    let zone: Zone
    let enabled: Bool
    let live: Bool
    var icon: String?
    var key: String { Pill.key(source, id) }
    var title: String { source + " / " + id }
}

final class Registered {
    let source: ReadingSource
    let zone: Zone
    let defaultOn: Bool
    var ids: [String] = []
    var sig: String?
    var timer: Timer?

    init(source: ReadingSource, zone: Zone, defaultOn: Bool) {
        self.source = source
        self.zone = zone
        self.defaultOn = defaultOn
    }
}

final class Controller: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static let own = Engine.reserved
    static let testSource = Engine.reserved + ".test"
    static let phone = "phone"
    static let builtIn = ["sitting", CalendarPill.source, HealthStatus.source, phone, "plugins"]
    static let zones: [String: Zone] = ["focus": .center]
    static let expected: [String: [String]] = [
        "battery": ["battery"],
        "system": ["cpu", "memory", "pressure", "disk", "thermal"],
        "network": ["online", "vpn"],
        "focus": ["focus"],
        "weather": ["temperature", "condition"],
    ]

    let settings = Settings()
    let store = Store()
    let model = SettingsModel()
    let window = SettingsWindow()
    var engine = Engine()
    var log = SourceLog()
    var rulesStamp: String?
    var rulesError: String?
    var bars: [Bar] = []
    var server: Server?
    var item: NSStatusItem?
    var drawn: String?
    var tracker = SittingTracker(threshold: 3600, breakLength: 300)
    var calendar: CalendarSource?
    var calendarText: String?
    var health: HealthBridge?
    var healthSig: String?
    var plugins: PluginRunner?
    var hiddenUntil: Date?
    var lastActiveDisplay: NSRect?
    var known: [String: KnownPill] = [:]
    var registered: [String: Registered] = [:]
    var registeredOrder: [String] = []
    var focus: FocusTimerSource?
    var updated: [String: Date] = [:]
    var pillActions: [String: [PillAction]] = [:]
    var pillDetail: [String: String] = [:]
    var ephemeralPills: Set<String> = []
    var menuActions: [MenuAction] = []
    var demoRun = 0
    var ticks = 0
    var signals: [DispatchSourceSignal] = []

    var reduced: Bool {
        settings.reducedMotion || (settings.followSystemMotion && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        WaterUnit.load(settings.d)
        let path = Paths.socket
        if UnixSocket.request(path, [Command.status.line]) != nil {
            FileHandle.standardError.write(Data("Glowline is already running\n".utf8))
            exit(0)
        }
        BarLayout.shared.start { [weak self] in self?.render() }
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
        log = SourceLog(names: settings.knownSources)
        for o in settings.knownPills {
            guard let source = o["source"], let id = o["id"] else { continue }
            // Prune legacy transient GodTerm tab IDs (t1234) that have no custom user rules.
            if source == "godterm", id.hasPrefix("t"), id.dropFirst().allSatisfy(\.isNumber),
               engine.set.pref(source, id) == nil {
                continue
            }
            let k = KnownPill(source: source, id: id, label: o["label"] ?? id, zone: Zone(rawValue: o["zone"] ?? "") ?? .center, measured: true)
            known[Pill.key(source, id)] = k
        }
        if known.count != settings.knownPills.count {
            let all = known.values.sorted { $0.source + $0.id < $1.source + $1.id }.prefix(200)
            settings.knownPills = all.map { ["source": $0.source, "id": $0.id, "label": $0.label, "zone": $0.zone.rawValue] }
        }
        model.controller = self
        wireClicks()
        loadRules()
        build()
        menu()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.build() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in self?.render() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, BarLayout.shared.settings.displays == .active else { return }
            self.render()
        }
        HistoryKeeper.shared.start()
        Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        let every = min(5, max(1, settings.sitSeconds / 10))
        Timer.scheduledTimer(withTimeInterval: every, repeats: true) { [weak self] _ in self?.sitting() }
        Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in self?.calendarTick() }
        if settings.calendarEnabled { setCalendar(true) }
        registerBuiltIn()
        plugins = PluginRunner(
            onCommands: { [weak self] commands in self?.pluginCommands(commands) },
            onStatusChange: { [weak self] in self?.syncModel() })
        plugins?.setEnabled(settings.pluginsEnabled)
        health = HealthBridge(
            defaults: settings.d,
            readings: { [weak self] rs in self?.healthReadings(rs) },
            phone: { [weak self] commands in self?.phoneMessages(commands) },
            moved: { [weak self] in self?.healthMoved() },
            changed: { [weak self] in self?.syncModel() })
        applyHealth()
        if let tab = ProcessInfo.processInfo.environment["GLOWLINE_OPEN_SETTINGS"], !tab.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.showSettings(tab: tab) }
        }
    }

    func applicationWillTerminate(_ n: Notification) {
        plugins?.stopAll()
        HistoryKeeper.shared.flush()
        server?.stop()
    }

    func application(_ application: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        health?.refresh()
    }

    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {}

    func build() {
        bars.forEach { $0.closeAll() }
        bars = NSScreen.screens.map { Bar(screen: $0) }
        drawn = nil
        render()
    }

    func tick() {
        ticks += 1
        let now = Date()
        var changed = store.expire(now: now)
        if let until = hiddenUntil, until <= now {
            hiddenUntil = nil
            changed = true
        }
        if BarLayout.shared.settings.displays == .active {
            let current = activeDisplayFrame()
            if current != lastActiveDisplay {
                lastActiveDisplay = current
                changed = true
            }
        }
        if ticks % 4 == 0 {
            loadRules()
            if let health, health.on != healthWanted { applyHealth() }
        }
        if ticks % 60 == 0 { changed = true }
        if ticks % 20 == 0 { HistoryKeeper.shared.tick({ self.store.snapshot().pills }, healthOn: settings.healthEnabled) }
        if engine.effect(store.effects, now: now).rawValue != drawn?.split(separator: "|").first.map(String.init) { changed = true }
        if changed { render() }
    }

    func activeDisplayFrame() -> NSRect? {
        if let main = NSScreen.main { return main.frame }
        let mouse = NSEvent.mouseLocation
        if let underMouse = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) { return underMouse.frame }
        return NSScreen.screens.first?.frame
    }

    func targetDisplayFrame(_ mode: DisplayTarget) -> NSRect? {
        switch mode {
        case .all: return nil
        case .primary: return NSScreen.screens.first?.frame
        case .active: return activeDisplayFrame()
        }
    }

    func barDisplayFrame(_ bar: Bar) -> NSRect? {
        if let s = bar.window.screen { return s.frame }
        return NSScreen.screens.first(where: { $0.frame.intersects(bar.window.frame) })?.frame
    }

    var hiddenTemporarily: Bool {
        hiddenUntil.map { $0 > Date() } ?? false
    }

    func render() {
        let now = Date()
        let snap = store.snapshot()
        let effect = engine.effect(store.effects, now: now)
        let pills = engine.present(snap.pills, now: now)
        let r = reduced
        let paused = settings.paused || hiddenTemporarily
        let displays = BarLayout.shared.settings.displays
        let targetFrame = targetDisplayFrame(displays)
        if displays == .active { lastActiveDisplay = targetFrame }
        let key = "\(effect.rawValue)|\(snap.burst)|\(r)|\(settings.thickness)"
        for b in bars {
            let showOnDisplay: Bool
            if displays == .all {
                showOnDisplay = true
            } else if let targetFrame, let barFrame = barDisplayFrame(b) {
                showOnDisplay = barFrame == targetFrame
            } else {
                showOnDisplay = false
            }
            b.setHidden(paused || !showOnDisplay)
            if key != drawn { b.strip(effect, reduced: r, extra: CGFloat(settings.thickness - 1)) }
            b.pills(pills, reduced: r)
        }
        drawn = key
    }

    func post(_ command: Command, note: Command? = nil) {
        let now = Date()
        let before = log.entries.count
        log.note(note ?? command, now: now)
        if log.entries.count != before { settings.knownSources = log.names }
        remember(command)
        switch command {
        case let .pill(source, id, _, _, _, _, _): updated[Pill.key(source, id)] = now
        case let .data(d): updated[Pill.key(d.source, d.id)] = now
        default: break
        }
        engine.route(command, now: now).forEach { store.apply($0, now: now) }
        if case let .data(d) = command { HistoryKeeper.shared.note(d, now: now) }
        if window.visible { syncModel() }
    }

    func remember(_ command: Command) {
        guard case let .data(d) = command, !Engine.exempt(d.source), d.ttl == nil else { return }
        let key = Pill.key(d.source, d.id)
        if ephemeralPills.contains(key) { return }
        let k = KnownPill(source: d.source, id: d.id, label: d.label ?? d.metric ?? d.id, zone: d.zone, measured: true)
        if known[key] == k { return }
        known[key] = k
        let all = known.values.sorted { $0.source + $0.id < $1.source + $1.id }.prefix(200)
        settings.knownPills = all.map { ["source": $0.source, "id": $0.id, "label": $0.label, "zone": $0.zone.rawValue] }
    }

    func pillRows() -> [PillRow] {
        struct Entry {
            var source: String
            var id: String
            var label: String
            var sent: Zone
            var live: Bool
            var seq: Int
        }
        var entries: [String: Entry] = [:]
        var seq = 0
        for p in store.snapshot().pills where !Engine.exempt(p.source) {
            if p.expires != nil && engine.set.pref(p.source, p.id) == nil { continue }
            let display = [p.label, p.metric].compactMap { $0 }.first { !$0.isEmpty }
                ?? (p.text.isEmpty ? p.id : p.text)
            entries[p.key] = Entry(source: p.source, id: p.id, label: display, sent: p.zone, live: true, seq: seq)
            seq += 1
        }
        for k in known.values.sorted(by: { $0.source + $0.id < $1.source + $1.id }) where entries[Pill.key(k.source, k.id)] == nil {
            entries[Pill.key(k.source, k.id)] = Entry(source: k.source, id: k.id, label: k.label, sent: k.zone, live: false, seq: seq)
            seq += 1
        }
        for p in engine.set.pills where entries[p.key] == nil {
            entries[p.key] = Entry(source: p.source, id: p.id, label: p.id, sent: p.zone ?? .center, live: false, seq: seq)
            seq += 1
        }
        var slots: [String: Int] = [:]
        for (i, p) in engine.set.pills.enumerated() { slots[p.key] = i }
        var out: [(Int, Int, Int, PillRow)] = []
        for (key, e) in entries {
            let prefs = engine.set.pref(e.source, e.id)
            let zone = prefs?.zone ?? engine.set.sources[e.source]?.zone ?? e.sent
            let row = PillRow(source: e.source, id: e.id, label: e.label, zone: zone, enabled: prefs?.enabled ?? true, live: e.live, icon: prefs?.icon)
            out.append((Zone.allCases.firstIndex(of: zone) ?? 0, slots[key] ?? Int.max, e.seq, row))
        }
        return out.sorted { ($0.0, $0.1, $0.2) < ($1.0, $1.1, $1.2) }.map(\.3)
    }

    func setPill(source: String, id: String, enabled: Bool) {
        var set = engine.set
        set.setPill(source: source, id: id, enabled: enabled)
        saveRules(set)
    }

    func movePill(source: String, id: String, zone: Zone, index: Int) {
        var set = engine.set
        let row = pillRows().filter { $0.zone == zone }.map { (source: $0.source, id: $0.id) }
        set.placePill(source: source, id: id, zone: zone, index: index, order: row)
        saveRules(set)
    }

    func setGoal(_ metric: String, _ value: Double?) {
        var set = engine.set
        set.goals[metric] = value.flatMap { $0 > 0 ? $0 : nil }
        saveRules(set)
    }

    func registerBuiltIn() {
        for source in builtInReadingSources(defaults: settings.d) {
            let id = source.sourceID
            if let f = source as? FocusTimerSource {
                focus = f
                f.onEvent = { [weak self] event in self?.focusEvent(event) }
            }
            register(source, zone: Controller.zones[id] ?? .right, defaultOn: source.defaultEnabled, expect: Controller.expected[id] ?? [])
        }
    }

    func focusEvent(_ event: FocusTimer.Event) {
        let text = event == .focusFinished ? "FOCUS DONE" : "BREAK OVER"
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.post(.pill(source: "focus", id: "finished", kind: .done, text: text, zone: Controller.zones["focus"] ?? .center, ttl: 20, open: nil))
            self.post(.strip(source: "focus", effect: .done, ttl: 6))
            self.render()
        }
    }

    func control(_ c: Control) -> String? {
        switch c {
        case let .focus(action):
            guard let focus else { return encode(["ok": false, "error": "the focus timer is not available"]) }
            if !readingOn("focus") { setReading("focus", true) }
            switch action {
            case let .start(minutes): focus.start(minutes: minutes)
            case let .rest(minutes): focus.rest(minutes: minutes)
            case .pause: focus.pause()
            case .resume: focus.resume()
            case .cancel: focus.cancel()
            }
            store.apply(.unpill(source: "focus", id: "finished"), now: Date())
            poll("focus")
        case let .source(id, on):
            switch id {
            case "sitting": setSitting(on)
            case CalendarPill.source: setCalendar(on)
            case HealthStatus.source: setHealth(on)
            case "plugins": setPlugins(on)
            default:
                if registered[id] != nil {
                    setReading(id, on)
                } else {
                    var set = engine.set
                    var p = set.sources[id] ?? SourcePrefs()
                    p.enabled = on
                    set.sources[id] = p.isDefault ? nil : p
                    saveRules(set)
                }
            }
        case let .config(key, value):
            setConfig(key, value)
        case let .water(action):
            return water(action)
        }
        return nil
    }

    var waterGlass: Double {
        WaterAmount.glass(settings.d.object(forKey: Control.Key.waterGlass.rawValue) as? Double)
    }

    var waterPresets: [WaterPreset] {
        if let s = settings.d.string(forKey: Control.Key.waterPresets.rawValue),
           let parsed = WaterPreset.parseList(s) {
            return parsed
        }
        if let list = settings.d.stringArray(forKey: Control.Key.waterPresets.rawValue),
           let parsed = WaterPreset.parseList(list.joined(separator: ",")) {
            return parsed
        }
        return WaterPreset.defaults()
    }

    var waterGoal: Double {
        engine.set.goals[WaterAmount.metric] ?? WaterAmount.defaultGoal
    }

    var waterCurrentMilliliters: Double {
        health?.waterTotal?.milliliters
            ?? store.snapshot().pills.first { $0.source == HealthStatus.source && $0.id == WaterAmount.metric }?.value
            ?? 0
    }

    func celebrateWaterGoal(before: Double, added: Double) {
        let goal = waterGoal
        guard goal > 0, before < goal, before + added >= goal else { return }
        post(.strip(source: Controller.own, effect: .done, ttl: 4))
        render()
    }

    func waterStatus() -> [String: Any] {
        var w: [String: Any] = [
            "glass": waterGlass,
            "canLog": health?.canLogWater ?? false,
            "presets": waterPresets.map { ["id": $0.id, "label": $0.label, "ml": $0.milliliters, "symbol": $0.symbol] },
        ]
        if let t = health?.waterTotal {
            w["waiting"] = t.waiting
            w["phoneHasNotSynced"] = t.stale
        }
        if let logs = health?.phoneLogsWater { w["phoneWritesToHealth"] = logs }
        return w
    }

    func water(_ action: WaterAction) -> String {
        guard let health else { return encode(["ok": false, "error": "health is not available"]) }
        switch action {
        case .undo:
            let reply = undoWater()
            return encode(reply)
        case let .glasses(n):
            return water(.log(milliliters: n * waterGlass))
        case let .log(milliliters):
            let before = waterCurrentMilliliters
            if let problem = health.logWater(milliliters) { return encode(["ok": false, "error": problem]) }
            celebrateWaterGoal(before: before, added: milliliters)
            var o: [String: Any] = ["ok": true, "logged": milliliters]
            if health.phoneLogsWater != true {
                o["note"] = "Shown on the bar now. It is written to Health once Log water from the Mac is switched on in the iPhone app, under What to share."
            } else {
                o["note"] = "Shown on the bar now. The iPhone writes it to Health the next time it wakes."
            }
            return encode(o)
        }
    }

    func undoWater() -> [String: Any] {
        guard let health else { return ["ok": false, "error": "health is not available"] }
        let last = IntakeQueue.lastUndoable(health.entries)
        guard let last else {
            let taken = health.entries.contains { $0.done }
            return ["ok": false, "error": taken ? "The iPhone already wrote the last entry to Health. Remove it in the Health app." : "There is no water entry to undo."]
        }
        health.undoWater { [weak self] result in
            guard let self else { return }
            switch result {
            case .removed: self.refreshWaterPopover()
            case .taken: self.say("WATER ALREADY IN HEALTH, UNDO THERE")
            case .nothing: self.say("NO WATER ENTRY TO UNDO")
            case .failed: self.say("UNDO FAILED, ICLOUD DID NOT ANSWER")
            }
        }
        return ["ok": true, "undoing": last.milliliters]
    }

    func say(_ text: String) {
        post(.pill(source: Controller.own, id: "water", kind: .info, text: text, zone: .center, ttl: 8, open: nil))
        render()
    }

    func clickWater(_ milliliters: Double) {
        let before = waterCurrentMilliliters
        if let problem = health?.logWater(milliliters) {
            say(problem.contains("signed") ? "WATER NEEDS THE SIGNED BUILD" : "TURN ON HEALTH FROM IPHONE FIRST")
            return
        }
        celebrateWaterGoal(before: before, added: milliliters)
    }

    func setConfig(_ key: String, _ value: ConfigValue) {
        switch value {
        case let .text(s): settings.d.set(s, forKey: key)
        case let .flag(b): settings.d.set(b, forKey: key)
        case let .number(n): settings.d.set(n, forKey: key)
        case let .list(l): settings.d.set(l, forKey: key)
        case .none: settings.d.removeObject(forKey: key)
        }
        if key == Control.Key.iconSet.rawValue {
            IconPrefs.reload(settings.d)
            syncModel()
            render()
            return
        }
        if key == WeatherSource.cityKey, value != .none {
            settings.d.removeObject(forKey: WeatherSource.latitudeKey)
            settings.d.removeObject(forKey: WeatherSource.longitudeKey)
        }
        for id in [ClockReading.source, WeatherReading.source] {
            registered[id]?.sig = nil
            poll(id)
            settle(id)
        }
        if key == Control.Key.waterPresets.rawValue || key == Control.Key.waterGlass.rawValue {
            refreshWaterPopover()
        }
        syncModel()
    }

    func register(_ source: ReadingSource, zone: Zone = .right, defaultOn: Bool = false, expect: [String] = []) {
        let id = source.sourceID
        registered[id]?.timer?.invalidate()
        if registered[id] == nil { registeredOrder.append(id) }
        let entry = Registered(source: source, zone: zone, defaultOn: defaultOn)
        entry.ids = expect
        for e in expect where known[Pill.key(id, e)] == nil {
            known[Pill.key(id, e)] = KnownPill(source: id, id: e, label: e, zone: zone, measured: true)
        }
        registered[id] = entry
        entry.timer = Timer.scheduledTimer(withTimeInterval: max(1, source.interval), repeats: true) { [weak self] _ in self?.poll(id) }
        poll(id)
        settle(id)
        syncModel()
    }

    func readingOn(_ id: String) -> Bool {
        guard let entry = registered[id] else { return false }
        return settings.readingOn(id, fallback: entry.defaultOn)
    }

    func setReading(_ id: String, _ on: Bool) {
        settings.setReadingOn(id, on)
        poll(id)
        if on { settle(id) }
        syncModel()
    }

    func settle(_ id: String) {
        guard id == WeatherReading.source else { return }
        for delay in [3.0, 8.0, 20.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.poll(id) }
        }
    }

    func poll(_ id: String) {
        guard let entry = registered[id] else { return }
        let now = Date()
        guard readingOn(id), engine.wanted(source: id, ids: entry.ids) else {
            entry.sig = nil
            if store.snapshot().pills.contains(where: { $0.source == id }) {
                store.apply(.clear(source: id), now: now)
                render()
            }
            return
        }
        let readings = entry.source.read()
        let sig = readings.map { "\($0.id)=\($0.text)|\($0.label)|\($0.icon)" }.joined(separator: "\n") + "#" + (rulesStamp ?? "")
        if sig == entry.sig { return }
        entry.sig = sig
        let ids = readings.map(\.id)
        for p in store.snapshot().pills where p.source == id && p.expires == nil && !ids.contains(p.id) { store.apply(.unpill(source: id, id: p.id), now: now) }
        entry.ids = Array(Set(entry.ids + ids)).sorted()
        for r in readings { post(.data(r.pill(source: id, zone: entry.zone))) }
        render()
    }

    func handle(_ line: String) -> String? {
        LooksStore.shared.note(line)
        noteActions(line)
        if let reply = HistoryKeeper.shared.handle(line) { return reply }
        do {
            if let c = try Control.parse(line) { return control(c) }
            let c = try Command.parse(line)
            if c == .status { return encode(status()) }
            post(c)
            render()
            return nil
        } catch {
            return encode(["ok": false, "error": "\(error)"])
        }
    }

    func status() -> [String: Any] {
        var o = store.status()
        if var sources = o["sources"] as? [String: [String: Any]] {
            for name in [CalendarPill.source, HealthStatus.source] {
                guard var one = sources[name] else { continue }
                one["pills"] = ((one["pills"] as? [[String: Any]]) ?? []).map { p -> [String: Any] in
                    var p = p
                    p["text"] = "(hidden)"
                    p["value"] = nil
                    return p
                }
                sources[name] = one
            }
            o["sources"] = sources
        }
        let h = health?.status ?? .off
        var hs: [String: Any] = ["enabled": settings.healthEnabled, "state": h.rawValue, "detail": h == .off ? healthNote() : h.text]
        if h == .error, let p = health?.problem { hs["problem"] = p }
        o["health"] = hs
        o["water"] = waterStatus()
        o["effect"] = engine.effect(store.effects, now: Date()).rawValue
        o["paused"] = settings.paused
        if let until = hiddenUntil, until > Date() {
            o["hiddenUntil"] = Int(until.timeIntervalSince1970)
        }
        o["displays"] = BarLayout.shared.settings.displays.rawValue
        o["plugins"] = [
            "enabled": settings.pluginsEnabled,
            "directory": Paths.plugins,
            "count": plugins?.specs.count ?? 0,
            "scripts": plugins?.statusEntries() ?? [],
        ]
        o["reducedMotion"] = reduced
        o["thickness"] = settings.thickness
        o["clickable"] = settings.clickable
        o["hitAreas"] = bars.reduce(0) { $0 + $1.hits.count }
        o["quietNow"] = engine.set.quietHours.active(at: Date())
        o["rulesFile"] = Paths.rules
        if let rulesError { o["rulesError"] = rulesError }
        var known: [String: [String: Any]] = [:]
        for row in rows() {
            var k: [String: Any] = ["enabled": enabled(row.name), "builtIn": row.builtIn, "last": row.last]
            if let z = engine.set.sources[row.name]?.zone { k["zone"] = z.rawValue }
            if let at = row.at { k["at"] = Int(at.timeIntervalSince1970) }
            known[row.name] = k
        }
        o["known"] = known
        o["goals"] = engine.set.goals
        if let focus {
            let t = focus.timer
            var f: [String: Any] = ["phase": t.phase.rawValue, "paused": t.paused, "completed": t.completed]
            if t.running { f["secondsLeft"] = Int(t.remaining(now: Date()).rounded(.up)) }
            o["focus"] = f
        }
        o["clockZones"] = settings.d.stringArray(forKey: ClockSource.zonesKey) ?? []
        o["weatherPlaceSet"] = (registered[WeatherReading.source]?.source as? WeatherSource)?.config.configured ?? false
        let hidden = [CalendarPill.source, HealthStatus.source]
        o["shown"] = engine.present(store.snapshot().pills, now: Date()).map { p -> [String: Any] in
            var one: [String: Any] = ["source": p.source, "id": p.id, "kind": p.kind.rawValue, "zone": p.zone.rawValue,
                                      "text": hidden.contains(p.source) ? "(hidden)" : p.text]
            if let m = p.mark { one["mark"] = m }
            if let v = p.open { one["open"] = v }
            if let f = p.pinned { one["form"] = f.rawValue }
            if let a = pillActions[p.key] { one["actions"] = a.map(\.title) }
            if let i = p.icon { one["icon"] = i }
            return one
        }
        var position: [Zone: Int] = [:]
        o["pills"] = pillRows().map { r -> [String: Any] in
            position[r.zone, default: 0] += 1
            return ["source": r.source, "id": r.id, "label": r.label, "zone": r.zone.rawValue, "enabled": r.enabled, "live": r.live,
                    "position": position[r.zone] ?? 1]
        }
        return o
    }

    func enabled(_ source: String) -> Bool {
        switch source {
        case "sitting": return settings.sittingEnabled
        case CalendarPill.source: return settings.calendarEnabled
        case HealthStatus.source: return settings.healthEnabled
        case "plugins": return settings.pluginsEnabled
        default: return registered[source] != nil ? readingOn(source) : (engine.set.sources[source]?.enabled ?? true)
        }
    }

    var builtIn: [String] { Controller.builtIn + registeredOrder }

    func rows() -> [SourceRow] {
        let fixed = builtIn
        let names = fixed + Set(log.names + Array(engine.set.sources.keys)).subtracting(fixed).sorted()
        return names.map { name in
            let e = log.entries[name]
            return SourceRow(name: name, builtIn: fixed.contains(name), last: e?.last ?? "", at: e?.at)
        }
    }

    func stamp() -> String {
        guard let a = try? FileManager.default.attributesOfItem(atPath: Paths.rules) else { return "none" }
        return "\((a[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)|\((a[.size] as? NSNumber)?.intValue ?? 0)"
    }

    func loadRules() {
        let now = stamp()
        if now == rulesStamp { return }
        rulesStamp = now
        guard let data = FileManager.default.contents(atPath: Paths.rules) else {
            var fresh = engine.set
            _ = fresh.seed()
            return saveRules(fresh)
        }
        do {
            var parsed = try RuleSet.parse(data)
            rulesError = nil
            store.apply(.unpill(source: Controller.own, id: "rules"), now: Date())
            if parsed.seed() { return saveRules(parsed) }
            engine = Engine(parsed)
        } catch {
            rulesError = "\(error)"
            store.apply(.pill(source: Controller.own, id: "rules", kind: .info, text: "RULES FILE ERROR", zone: .right, ttl: nil, open: nil), now: Date())
        }
        syncModel()
        render()
    }

    func saveRules(_ wanted: RuleSet) {
        let path = Paths.rules
        let fm = FileManager.default
        var set = wanted
        if rulesStamp != nil, stamp() != rulesStamp, rulesError == nil, let data = fm.contents(atPath: path), let disk = try? RuleSet.parse(data) {
            set = RuleSet.merged(base: engine.set, mine: wanted, disk: disk)
        }
        if !set.problems.isEmpty {
            engine = Engine(set)
            syncModel()
            return render()
        }
        try? fm.createDirectory(atPath: Paths.home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        if rulesError != nil {
            let bad = path + ".bad"
            try? fm.removeItem(atPath: bad)
            try? fm.copyItem(atPath: path, toPath: bad)
        }
        engine = Engine(set)
        do {
            try set.json().write(to: URL(fileURLWithPath: path), options: [.atomic])
            rulesError = nil
            store.apply(.unpill(source: Controller.own, id: "rules"), now: Date())
        } catch {
            rulesError = "cannot write \(path)"
        }
        rulesStamp = stamp()
        syncModel()
        render()
    }

    func syncModel() {
        var on: [String: Bool] = [:]
        for id in registeredOrder { on[id] = readingOn(id) }
        var titles: [String: String] = [:]
        for (id, entry) in registered {
            let summary = (entry.source as? BuiltInReadingSource)?.summary
            titles[id] = summary.map { entry.source.title + ": " + $0 } ?? entry.source.title
        }
        model.load(set: engine.set, rows: rows(), error: rulesError, settings: settings, calendarNote: calendarNote(), healthNote: healthNote(),
                   pluginsNote: pluginsNote(), pills: pillRows(), readingOn: on, readingTitles: titles)
    }

    func setPlugins(_ on: Bool) {
        settings.pluginsEnabled = on
        plugins?.setEnabled(on)
        syncModel()
        render()
    }

    func pluginCommands(_ commands: [Command]) {
        guard !commands.isEmpty else { return }
        for command in commands { post(command) }
        render()
    }

    func pluginsNote() -> String {
        plugins?.note ?? "Off. Put executable scripts in plugins/ and turn on to run them."
    }

    func healthNote() -> String {
        if settings.healthEnabled && !healthWanted { return "On, but every health pill and phone messages are switched off, so nothing is fetched." }
        return health?.note ?? HealthStatus.off.text
    }

    func calendarNote() -> String {
        guard settings.calendarEnabled else { return "Off. Shows your next event today with a countdown." }
        switch CalendarSource.access {
        case .allowed: return "Showing your next event today"
        case .undecided: return "Waiting for you to allow calendar access"
        case .denied: return "No access. Allow Glowline in System Settings, Privacy & Security, Calendars."
        }
    }

    func test(_ rule: Rule, sample text: String) -> String {
        var r = rule
        r.enabled = true
        let one = Engine(RuleSet(rules: [r], goals: engine.set.goals))
        let body = text.trimmingCharacters(in: .whitespaces).isEmpty ? "Sample message" : text
        let from = r.source == "*" ? "sample" : r.source
        let sample: Command
        if r.measures {
            let metric = r.metric.flatMap { $0.isEmpty ? nil : $0 } ?? "sample"
            if let st = r.state, !st.isEmpty {
                let name = body.trimmingCharacters(in: .whitespaces).isEmpty || body == "Sample message" ? st : body
                sample = .data(DataPill(source: from, id: "sample", kind: r.kind ?? .info, zone: .center, metric: metric, value: 0, label: metric, nature: .state, states: [name]))
            } else {
                let typed = Double(body.trimmingCharacters(in: .whitespaces))
                let guess = r.atLeast ?? r.above.map { $0 + 1 } ?? r.below.map { $0 - 1 } ?? r.atMost ?? 0
                sample = .data(DataPill(source: from, id: "sample", kind: r.kind ?? .info, zone: .center, metric: metric, value: typed ?? guess, label: metric))
            }
        } else {
            sample = .pill(source: from, id: "sample", kind: r.kind ?? .info, text: body, zone: .center, ttl: nil, open: nil)
        }
        let trial = Store()
        let now = Date()
        let routed = one.route(sample)
        routed.forEach { trial.apply($0, now: now) }
        store.apply(.clear(source: Controller.testSource), now: now)
        for p in one.present(trial.snapshot().pills) {
            let life = r.restyles ? r.setTtl.map { $0 == 0 ? 6 : min($0, 8) } ?? 6 : 6
            store.apply(.pill(source: Controller.testSource, id: "sample", kind: p.kind, text: p.text, zone: p.zone, ttl: life, open: nil), now: now)
        }
        for case let .strip(_, effect, ttl) in routed {
            store.apply(.strip(source: Controller.testSource, effect: effect, ttl: min(ttl ?? 6, 8)), now: now)
        }
        render()
        return one.describe(r, sample: sample)
    }

    func sitting() {
        let source = "sitting"
        guard settings.sittingEnabled, engine.shows(source, "move") else {
            store.apply(.clear(source: source), now: Date())
            return render()
        }
        let any = CGEventType(rawValue: UInt32.max) ?? .null
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any)
        let now = Date()
        if let sat = tracker.tick(idle: idle, now: now) {
            post(.strip(source: source, effect: .wave, ttl: nil))
            post(.data(DataPill(source: source, id: "move", kind: .needs, text: SittingTracker.label(sat), zone: .left, metric: "sitting",
                                value: (sat / 60).rounded(.down), unit: "min", label: "sitting")))
        } else {
            store.apply(.clear(source: source), now: now)
        }
        render()
    }

    func setCalendar(_ on: Bool) {
        settings.calendarEnabled = on
        calendarText = nil
        if on {
            if calendar == nil { calendar = CalendarSource { [weak self] in self?.calendarTick() } }
            if CalendarSource.access == .undecided {
                calendar?.request { [weak self] in
                    self?.calendarTick()
                    self?.syncModel()
                }
            }
        } else {
            calendar = nil
        }
        calendarTick()
        syncModel()
    }

    func calendarTick() {
        let source = CalendarPill.source
        let now = Date()
        guard settings.calendarEnabled, engine.shows(source, CalendarPill.id), let calendar, let next = CalendarPill.next(calendar.events(now: now), now: now) else {
            if calendarText != "" {
                calendarText = ""
                store.apply(.clear(source: source), now: now)
                render()
            }
            return
        }
        let sig = next.text + "|" + next.kind.rawValue
        if sig == calendarText { return }
        calendarText = sig
        post(.pill(source: source, id: CalendarPill.id, kind: next.kind, text: next.text, zone: .right, ttl: nil, open: nil),
             note: .pill(source: source, id: CalendarPill.id, kind: next.kind, text: "next event", zone: .right, ttl: nil, open: nil))
        render()
    }

    var healthPillsWanted: Bool {
        engine.wanted(source: HealthStatus.source, ids: HealthPills.ids)
    }

    var healthWanted: Bool {
        settings.healthEnabled && (healthPillsWanted || engine.enabled(Controller.phone))
    }

    func phoneMessages(_ commands: [Command]) {
        guard settings.healthEnabled else { return }
        commands.forEach { post($0) }
        render()
    }

    func setHealth(_ on: Bool) {
        settings.healthEnabled = on
        applyHealth()
    }

    func applyHealth() {
        let on = healthWanted
        healthSig = nil
        if !on { store.apply(.clear(source: HealthStatus.source), now: Date()) }
        health?.set(on)
        if on && HealthBridge.pushes { NSApp.registerForRemoteNotifications() }
        syncModel()
        render()
    }

    func healthReadings(_ readings: [Reading]?) {
        let source = HealthStatus.source
        guard settings.healthEnabled else { return }
        let now = Date()
        guard healthPillsWanted, let readings else {
            if healthSig != "" {
                healthSig = ""
                store.apply(.clear(source: source), now: now)
                render()
            }
            return
        }
        let sig = readings.map { "\($0.id)=\($0.text)\($0.icon)\($0.label)" }.joined(separator: "|")
        if sig == healthSig {
            refreshWaterPopover()
            return
        }
        healthSig = sig
        let ids = readings.map(\.id)
        for p in store.snapshot().pills where p.source == source && !ids.contains(p.id) { store.apply(.unpill(source: source, id: p.id), now: now) }
        for r in readings {
            post(.data(r.pill(source: source, zone: .left)),
                 note: .pill(source: source, id: r.id, kind: .info, text: "today's numbers", zone: .left, ttl: nil, open: nil))
        }
        render()
        refreshWaterPopover()
    }

    func healthMoved() {
        tracker.moved()
        sitting()
    }

    func demo() {
        demoRun += 1
        let run = demoRun
        var at = 0.0
        for step in Demo.steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + at) { [weak self] in
                guard let self, self.demoRun == run else { return }
                step.commands.forEach { self.post($0) }
                self.render()
            }
            at += step.seconds
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + at) { [weak self] in
            guard let self, self.demoRun == run else { return }
            Demo.end.forEach { self.post($0) }
            self.render()
        }
    }

    func showSettings(tab: String? = nil) {
        syncModel()
        if let tab {
            let parts = tab.split(separator: ":", maxSplits: 1).map(String.init)
            model.tab = parts[0]
            if parts.count == 2 {
                if parts[0] == "pills" { model.focusPill = parts[1] } else { model.selected = parts[1] }
            }
        }
        window.show(model)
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
        func add(_ title: String, _ action: Selector, on: Bool = false, tag: Int = 0, key: String = "") {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.target = self
            i.state = on ? .on : .off
            i.tag = tag
            m.addItem(i)
        }
        add("Pause", #selector(togglePause), on: settings.paused)
        if let until = hiddenUntil, until > Date() {
            let f = DateFormatter()
            f.dateFormat = "HH:mm"
            add("Hidden until \(f.string(from: until)) (Resume)", #selector(toggleHideHour), on: true)
        } else {
            add("Hide for 1 hour", #selector(toggleHideHour))
        }
        add("Reduced motion", #selector(toggleReduced), on: settings.reducedMotion)
        add("Follow system Reduce Motion", #selector(toggleFollow), on: settings.followSystemMotion)
        add("Sitting reminder", #selector(toggleSitting), on: settings.sittingEnabled)
        add("Health from iPhone", #selector(toggleHealth), on: settings.healthEnabled)
        add("Pills are clickable", #selector(toggleClickable), on: settings.clickable)
        m.addItem(.separator())
        add("Strip thickness 1", #selector(setThickness(_:)), on: settings.thickness == 1, tag: 1)
        add("Strip thickness 2", #selector(setThickness(_:)), on: settings.thickness == 2, tag: 2)
        m.addItem(.separator())
        add("Settings...", #selector(openSettings), key: ",")
        add("Run demo", #selector(runDemo))
        add("Install Command Line Tool...", #selector(installTool))
        m.addItem(.separator())
        add("Quit Glowline", #selector(quit))
    }

    @objc func installTool() { CommandLineTool.ask() }

    func setReduced(_ on: Bool) {
        settings.reducedMotion = on
        syncModel()
        render()
    }

    func setFollow(_ on: Bool) {
        settings.followSystemMotion = on
        syncModel()
        render()
    }

    func setSitting(_ on: Bool) {
        settings.sittingEnabled = on
        syncModel()
        sitting()
    }

    func setThickness(to value: Int) {
        settings.thickness = value
        syncModel()
        render()
    }

    @objc func togglePause() {
        settings.paused.toggle()
        render()
    }

    @objc func toggleHideHour() {
        if hiddenTemporarily {
            hiddenUntil = nil
        } else {
            hiddenUntil = Date().addingTimeInterval(3600)
        }
        render()
    }

    @objc func toggleReduced() { setReduced(!settings.reducedMotion) }

    @objc func toggleFollow() { setFollow(!settings.followSystemMotion) }

    @objc func toggleSitting() { setSitting(!settings.sittingEnabled) }

    @objc func toggleHealth() { setHealth(!settings.healthEnabled) }

    @objc func toggleClickable() { setClickable(!settings.clickable) }

    @objc func setThickness(_ sender: NSMenuItem) { setThickness(to: sender.tag) }

    @objc func openSettings() { showSettings() }

    @objc func runDemo() { demo() }

    @objc func quit() { NSApp.terminate(nil) }
}
