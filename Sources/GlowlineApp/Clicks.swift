import AppKit
import GlowlineCore
import GlowlineHealthKit

final class HitView: NSView {
    var pill: Pill
    private var pressed = false
    private var hover: DispatchWorkItem?

    init(pill: Pill, frame: NSRect) {
        self.pill = pill
        super.init(frame: frame)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with event: NSEvent) {
        endHover()
        if event.modifierFlags.contains(.control) {
            Bar.onMenu?(pill, event, self)
            return
        }
        pressed = true
    }

    override func mouseUp(with event: NSEvent) {
        guard pressed else { return }
        pressed = false
        if bounds.contains(convert(event.locationInWindow, from: nil)) { Bar.onClick?(pill) }
    }

    override func rightMouseDown(with event: NSEvent) {
        endHover()
        Bar.onMenu?(pill, event, self)
    }

    override func mouseEntered(with event: NSEvent) {
        Bar.hover(key: pill.key, on: true, from: self)
        hover?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, let w = self.window, let text = Bar.tipText?(self.pill) else { return }
            Tip.shared.show(text, under: w.frame)
        }
        hover = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    override func mouseExited(with event: NSEvent) { endHover() }

    func endHover() {
        Bar.hover(key: pill.key, on: false, from: self)
        hover?.cancel()
        hover = nil
        Tip.shared.hide()
    }
}

final class HitPanel: NSPanel {
    let hit: HitView

    init(pill: Pill, frame: NSRect, level: NSWindow.Level) {
        hit = HitView(pill: pill, frame: NSRect(origin: .zero, size: frame.size))
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = NSColor(white: 0, alpha: 0.01)
        hasShadow = false
        ignoresMouseEvents = false
        isMovable = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        self.level = level
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        hit.autoresizingMask = [.width, .height]
        contentView = hit
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class Tip {
    static let shared = Tip()

    private var panel: NSPanel?
    private let label = NSTextField(labelWithString: "")

    func show(_ text: String, under anchor: NSRect) {
        let p = panel ?? make()
        panel = p
        label.stringValue = text
        let size = label.sizeThatFits(NSSize(width: 360, height: 200))
        let w = ceil(size.width) + 20
        let h = ceil(size.height) + 14
        var x = anchor.midX - w / 2
        if let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchor) }) ?? NSScreen.main {
            x = min(max(screen.frame.minX + 6, x), screen.frame.maxX - w - 6)
        }
        p.setFrame(NSRect(x: x, y: anchor.minY - h - 8, width: w, height: h), display: true)
        label.frame = NSRect(x: 10, y: 7, width: w - 20, height: h - 14)
        p.orderFrontRegardless()
    }

    func hide() { panel?.orderOut(nil) }

    private func make() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.isReleasedWhenClosed = false
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 4)
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        let v = NSVisualEffectView()
        v.material = .popover
        v.blendingMode = .behindWindow
        v.state = .active
        v.wantsLayer = true
        v.layer?.cornerRadius = 8
        v.layer?.masksToBounds = true
        v.layer?.borderWidth = 0.5
        v.layer?.borderColor = NSColor.separatorColor.cgColor
        label.font = NSFont.systemFont(ofSize: 11.5)
        label.textColor = .labelColor
        label.maximumNumberOfLines = 6
        label.lineBreakMode = .byWordWrapping
        v.addSubview(label)
        p.contentView = v
        return p
    }
}

extension Bar {
    func syncHits(_ areas: [(pill: Pill, frame: NSRect)]) {
        let on = Bar.clickable() && window.isVisible
        var keep: Set<String> = []
        if on {
            let origin = window.frame.origin
            let level = NSWindow.Level(rawValue: window.level.rawValue + 1)
            for a in areas {
                let frame = NSRect(x: origin.x + a.frame.minX, y: origin.y + a.frame.minY, width: a.frame.width, height: a.frame.height).integral
                guard frame.width >= 4, frame.height >= 4 else { continue }
                let key = a.pill.key
                keep.insert(key)
                if let p = hits[key] {
                    p.hit.pill = a.pill
                    if p.frame != frame { p.setFrame(frame, display: false) }
                } else {
                    let p = HitPanel(pill: a.pill, frame: frame, level: level)
                    hits[key] = p
                    p.orderFrontRegardless()
                }
            }
        }
        for (key, p) in hits where !keep.contains(key) {
            p.hit.endHover()
            p.close()
            hits[key] = nil
        }
    }

    func closeAll() {
        syncHits([])
        window.close()
    }
}

final class MenuAction: NSObject {
    let run: () -> Void

    init(_ run: @escaping () -> Void) { self.run = run }

    @objc func fire() { run() }
}

extension Controller {
    func wireClicks() {
        Bar.clickable = { [weak self] in self?.settings.clickable ?? false }
        Bar.onClick = { [weak self] p in self?.clicked(p) }
        Bar.onMenu = { [weak self] p, event, view in self?.pillMenu(p, event: event, view: view) }
        Bar.tipText = { [weak self] p in self?.tip(p) }
    }

    func setClickable(_ on: Bool) {
        settings.clickable = on
        syncModel()
        render()
    }

    func noteActions(_ line: String) {
        guard let m = Actions.parseMeta(line) else { return }
        pillActions[m.key] = m.actions.isEmpty ? nil : m.actions
        pillDetail[m.key] = m.detail
        if m.ephemeral {
            ephemeralPills.insert(m.key)
            known.removeValue(forKey: m.key)
        } else {
            ephemeralPills.remove(m.key)
        }
        if pillActions.count > 300 || pillDetail.count > 300 {
            let live = Set(store.snapshot().pills.map(\.key))
            pillActions = pillActions.filter { live.contains($0.key) }
            pillDetail = pillDetail.filter { live.contains($0.key) }
            ephemeralPills = ephemeralPills.intersection(live)
        }
    }

    func tip(_ p: Pill) -> String {
        if p.source == "glowline.layout" { return "More pills than fit here.\nClick to manage pills." }
        var lines = [p.text]
        if let d = pillDetail[p.key], !d.isEmpty, d != p.text { lines.append(d) }
        let name = [p.label, p.metric].compactMap { $0 }.first { !$0.isEmpty }
        lines.append(name.map { "\(p.source) / \(p.id)  ·  \($0)" } ?? "\(p.source) / \(p.id)")
        if let at = updated[p.key] { lines.append("Updated " + Actions.age(Date().timeIntervalSince(at))) }
        if !(pillActions[p.key] ?? []).isEmpty { lines.append("Click for actions") }
        else if Actions.url(p.open) != nil { lines.append("Click to open") }
        lines.append("Right click for options")
        return lines.joined(separator: "\n")
    }

    func openLink(_ text: String?) -> Bool {
        guard let url = Actions.url(text) else { return false }
        NSWorkspace.shared.open(url)
        return true
    }

    func runAction(_ a: PillAction) {
        if let postURL = Actions.loopbackPostURL(a.post) {
            var req = URLRequest(url: postURL)
            req.httpMethod = "POST"
            req.timeoutInterval = 3
            URLSession.shared.dataTask(with: req) { _, _, _ in }.resume()
            return
        }
        _ = openLink(a.open)
    }

    func clicked(_ p: Pill) {
        if p.source == "glowline.layout" { return showSettings(tab: "pills") }
        let hasExtra = !(pillActions[p.key] ?? []).isEmpty || (pillDetail[p.key]?.isEmpty == false)
        if hasExtra { return showActionPopover(p) }
        if openLink(p.open) { return }
        if chartOnClick(p) { return showChart(p) }
        switch p.source {
        case HealthStatus.source where p.id == WaterAmount.metric:
            showWaterPopover(p)
        case CalendarPill.source:
            if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
                NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
            }
        case "focus" where p.id == "focus":
            showFocusPopover(p)
        default:
            showSettings(tab: "pills:" + p.key)
        }
    }

    func waterChoices() -> [Double] {
        let us = WaterUnit.current.resolved() == .us
        let fixed = us ? [8 * WaterAmount.ounce, 16 * WaterAmount.ounce] : [250.0, 500.0]
        var out: [Double] = []
        for ml in [waterGlass] + fixed where !out.contains(where: { abs($0 - ml) < 1 }) { out.append(ml) }
        return out.sorted()
    }

    func hidePill(_ p: Pill) { setPill(source: p.source, id: p.id, enabled: false) }

    func hideSource(_ source: String) {
        _ = control(.source(id: source, on: false))
        render()
    }

    func movePill(_ p: Pill, to zone: Zone) {
        movePill(source: p.source, id: p.id, zone: zone, index: Int.max)
    }

    func setForm(_ p: Pill, _ form: PillForm?) {
        var set = engine.set
        set.setPill(source: p.source, id: p.id, form: form)
        saveRules(set)
    }

    func mute(_ p: Pill, seconds: TimeInterval) {
        var set = engine.set
        set.mutePill(source: p.source, id: p.id, until: Date().addingTimeInterval(seconds))
        saveRules(set)
    }

    func showAllPills() {
        var set = engine.set
        if set.showAll() > 0 { saveRules(set) }
    }

    func pillMenu(_ p: Pill, event: NSEvent, view: NSView) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        var held: [MenuAction] = []
        func add(_ title: String, to m: NSMenu, on: Bool = false, image: NSImage? = nil, _ run: @escaping () -> Void) {
            let action = MenuAction(run)
            held.append(action)
            let item = NSMenuItem(title: title, action: #selector(MenuAction.fire), keyEquivalent: "")
            item.target = action
            item.state = on ? .on : .off
            item.image = image
            m.addItem(item)
        }
        let plain = p.source != "glowline.layout" && !Engine.exempt(p.source)
        if plain {
            let spec = Icons.resolve(p, set: IconPrefs.set)
            let header = NSMenuItem(title: pillMenuTitle(p, spec: spec), action: nil, keyEquivalent: "")
            header.isEnabled = false
            header.image = IconPainter.menuImage(spec)
            menu.addItem(header)
            menu.addItem(.separator())
            let extra = pillActions[p.key] ?? []
            for a in extra {
                let sym = a.title.lowercased().contains("approve") ? "checkmark.circle"
                    : a.title.lowercased().contains("deny") ? "xmark.circle"
                    : a.title.lowercased().contains("interrupt") ? "stop.circle"
                    : "arrow.up.right.square"
                add(a.title, to: menu, image: IconPainter.menuSymbol(sym)) { [weak self] in self?.runAction(a) }
            }
            if Actions.url(p.open) != nil { add("Open", to: menu, image: IconPainter.menuSymbol("arrow.up.right.square")) { [weak self] in _ = self?.openLink(p.open) } }
            if !extra.isEmpty || Actions.url(p.open) != nil { menu.addItem(.separator()) }
            if p.source == HealthStatus.source && p.id == WaterAmount.metric {
                for preset in waterPresets {
                    let amount = WaterAmount.short(preset.milliliters)
                    let title = preset.label.caseInsensitiveCompare(amount) == .orderedSame
                        ? "+\(amount)"
                        : "+\(amount) \u{00B7} \(preset.label)"
                    let sym = IconPainter.exists(preset.symbol) ? preset.symbol : "drop.fill"
                    add(title, to: menu, image: IconPainter.menuSymbol(sym)) { [weak self] in self?.clickWater(preset.milliliters) }
                }
                add("Undo Last", to: menu, image: IconPainter.menuSymbol("arrow.uturn.backward")) { [weak self] in
                    guard let self else { return }
                    let reply = self.undoWater()
                    if reply["ok"] as? Bool != true {
                        self.say((reply["error"] as? String ?? "").contains("already") ? "WATER ALREADY IN HEALTH, UNDO THERE" : "NO WATER ENTRY TO UNDO")
                    }
                }
                menu.addItem(.separator())
            }
            if canChart(p) {
                add("Show Chart", to: menu, image: IconPainter.menuSymbol("chart.xyaxis.line")) { [weak self] in self?.showChart(p) }
                menu.addItem(.separator())
            }
            add("Hide This Pill", to: menu, image: IconPainter.menuSymbol("eye.slash")) { [weak self] in self?.hidePill(p) }
            add("Hide Everything from \(p.source)", to: menu, image: IconPainter.menuSymbol("eye.slash.circle")) { [weak self] in self?.hideSource(p.source) }
            add("Mute for 1 Hour", to: menu, image: IconPainter.menuSymbol("bell.slash")) { [weak self] in self?.mute(p, seconds: 3600) }
            menu.addItem(.separator())
            let move = NSMenu()
            for (zone, title) in [(Zone.left, "Left"), (.center, "Center"), (.right, "Right")] {
                add(title, to: move, on: p.zone == zone) { [weak self] in self?.movePill(p, to: zone) }
            }
            let moveItem = NSMenuItem(title: "Move to", action: nil, keyEquivalent: "")
            moveItem.image = IconPainter.menuSymbol("arrow.left.and.right")
            moveItem.submenu = move
            menu.addItem(moveItem)
            let forms = NSMenu()
            add("Automatic", to: forms, on: p.pinned == nil) { [weak self] in self?.setForm(p, nil) }
            for (form, title) in [(PillForm.full, "Full"), (.compact, "Compact"), (.icon, "Icon")] {
                add(title, to: forms, on: p.pinned == form) { [weak self] in self?.setForm(p, form) }
            }
            let formItem = NSMenuItem(title: "Show as", action: nil, keyEquivalent: "")
            formItem.image = IconPainter.menuSymbol("rectangle.compress.vertical")
            formItem.submenu = forms
            menu.addItem(formItem)
            menu.addItem(.separator())
        }
        add("Glowline Settings...", to: menu, image: IconPainter.menuSymbol("gearshape")) { [weak self] in self?.showSettings(tab: plain ? "pills:" + p.key : "pills") }
        menuActions = held
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }

    func pillMenuTitle(_ p: Pill, spec: IconSpec?) -> String {
        let name = chartTitle(for: p)
        if case let .text(t)? = spec, !t.isEmpty { return "\(t) \(name)" }
        return name
    }
}
