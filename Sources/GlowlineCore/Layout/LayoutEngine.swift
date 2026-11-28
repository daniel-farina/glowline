import Foundation

public struct Span: Equatable, Sendable {
    public var min: Double
    public var max: Double

    public init(_ min: Double, _ max: Double) {
        self.min = Swift.min(min, max)
        self.max = Swift.max(min, max)
    }

    public var width: Double { max - min }
    public func contains(_ x: Double) -> Bool { x >= min && x <= max }
    public func overlaps(_ o: Span) -> Bool { min < o.max && o.min < max }
}

public enum PillForm: String, Codable, CaseIterable, Sendable, Comparable {
    case full, compact, icon

    public static func < (a: PillForm, b: PillForm) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }
}

public enum CompactMode: String, Codable, CaseIterable, Sendable {
    case auto, always, never
}

public enum HiddenBarMode: String, Codable, CaseIterable, Sendable {
    case stripOnly, urgent, all
}

public enum Placing: String, Codable, CaseIterable, Sendable {
    case auto, afterMenus, centered, beforeStatus
}

public enum Slot: String, CaseIterable, Sendable {
    case leading, middle, trailing
}

public enum DisplayTarget: String, Codable, CaseIterable, Sendable {
    case all, primary, active
}

public struct LayoutSettings: Codable, Equatable, Sendable {
    public var compact: CompactMode
    public var hiddenBar: HiddenBarMode
    public var dropBelow: Bool
    public var useAccessibility: Bool
    public var margin: Double
    public var gap: Double
    public var compactBelowWidth: Double
    public var left: Placing
    public var center: Placing
    public var right: Placing
    public var displays: DisplayTarget

    public init(compact: CompactMode = .auto, hiddenBar: HiddenBarMode = .urgent, dropBelow: Bool = false, useAccessibility: Bool = false,
                margin: Double = 10, gap: Double = 10, compactBelowWidth: Double = 1500,
                left: Placing = .auto, center: Placing = .auto, right: Placing = .auto, displays: DisplayTarget = .all) {
        self.compact = compact
        self.hiddenBar = hiddenBar
        self.dropBelow = dropBelow
        self.useAccessibility = useAccessibility
        self.margin = margin
        self.gap = gap
        self.compactBelowWidth = compactBelowWidth
        self.left = left
        self.center = center
        self.right = right
        self.displays = displays
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = LayoutSettings()
        compact = (try? c.decode(CompactMode.self, forKey: .compact)) ?? d.compact
        hiddenBar = (try? c.decode(HiddenBarMode.self, forKey: .hiddenBar)) ?? d.hiddenBar
        dropBelow = (try? c.decode(Bool.self, forKey: .dropBelow)) ?? d.dropBelow
        useAccessibility = (try? c.decode(Bool.self, forKey: .useAccessibility)) ?? d.useAccessibility
        margin = Swift.min(60, Swift.max(0, (try? c.decode(Double.self, forKey: .margin)) ?? d.margin))
        gap = Swift.min(40, Swift.max(2, (try? c.decode(Double.self, forKey: .gap)) ?? d.gap))
        compactBelowWidth = (try? c.decode(Double.self, forKey: .compactBelowWidth)) ?? d.compactBelowWidth
        left = (try? c.decode(Placing.self, forKey: .left)) ?? d.left
        center = (try? c.decode(Placing.self, forKey: .center)) ?? d.center
        right = (try? c.decode(Placing.self, forKey: .right)) ?? d.right
        displays = (try? c.decode(DisplayTarget.self, forKey: .displays)) ?? d.displays
    }

    public func placing(_ zone: Zone) -> Placing {
        switch zone {
        case .left: return left
        case .center: return center
        case .right: return right
        }
    }

    public func slot(_ zone: Zone) -> Slot {
        switch placing(zone) {
        case .afterMenus: return .leading
        case .centered: return .middle
        case .beforeStatus: return .trailing
        case .auto:
            switch zone {
            case .left: return .leading
            case .center: return .middle
            case .right: return .trailing
            }
        }
    }
}

public struct LayoutPill: Equatable, Sendable {
    public var key: String
    public var zone: Zone
    public var urgent: Bool
    public var priority: Int
    public var full: Double
    public var compact: Double
    public var icon: Double
    public var pinned: PillForm?

    public init(key: String, zone: Zone, urgent: Bool = false, priority: Int = 0, full: Double, compact: Double, icon: Double, pinned: PillForm? = nil) {
        self.key = key
        self.zone = zone
        self.urgent = urgent
        self.priority = priority
        self.full = full
        self.compact = Swift.min(compact, full)
        self.icon = Swift.min(icon, Swift.min(compact, full))
        self.pinned = pinned
    }

    public func form(_ wanted: PillForm) -> PillForm {
        if let pinned { return pinned }
        return urgent && wanted == .icon ? .compact : wanted
    }

    public func width(_ wanted: PillForm) -> Double {
        switch form(wanted) {
        case .full: return full
        case .compact: return compact
        case .icon: return icon
        }
    }
}

public struct LayoutInput: Equatable, Sendable {
    public var width: Double
    public var occupied: [Span]
    public var notch: Span?
    public var barHidden: Bool
    public var pills: [LayoutPill]
    public var moreWidth: Double

    public init(width: Double, occupied: [Span] = [], notch: Span? = nil, barHidden: Bool = false, pills: [LayoutPill], moreWidth: Double = 44) {
        self.width = width
        self.occupied = occupied
        self.notch = notch
        self.barHidden = barHidden
        self.pills = pills
        self.moreWidth = moreWidth
    }
}

public struct Placement: Equatable, Sendable {
    public var key: String
    public var x: Double
    public var width: Double
    public var form: PillForm
    public var row: Int

    public var span: Span { Span(x, x + width) }
}

public struct MorePill: Equatable, Sendable {
    public var slot: Slot
    public var count: Int
    public var x: Double
    public var width: Double
    public var row: Int
    public var urgent: Bool

    public var span: Span { Span(x, x + width) }
}

public struct LayoutResult: Equatable, Sendable {
    public var placements: [Placement] = []
    public var more: [MorePill] = []
    public var hidden: [String] = []

    public func placement(_ key: String) -> Placement? { placements.first { $0.key == key } }
}

public enum LayoutEngine {
    public static let minGap: Double = 4
    public static let useful: Double = 30

    public static func startsCompact(_ input: LayoutInput, _ s: LayoutSettings) -> Bool {
        switch s.compact {
        case .always: return true
        case .never: return false
        case .auto: return input.notch != nil || input.width < s.compactBelowWidth
        }
    }

    public static func free(width: Double, blocked: [Span], margin: Double) -> [Span] {
        let grown = blocked.filter { $0.width > 0 }.map { Span($0.min - margin, $0.max + margin) }.sorted { $0.min < $1.min }
        var out: [Span] = []
        var cursor = margin
        let end = width - margin
        for b in grown {
            if b.min > cursor { out.append(Span(cursor, Swift.min(b.min, end))) }
            cursor = Swift.max(cursor, b.max)
            if cursor >= end { break }
        }
        if cursor < end { out.append(Span(cursor, end)) }
        return out.filter { $0.width >= useful }
    }

    public static func layout(_ input: LayoutInput, _ s: LayoutSettings = LayoutSettings()) -> LayoutResult {
        var result = LayoutResult()
        var pills = input.pills
        var blocked = input.occupied
        if input.barHidden {
            blocked = []
            switch s.hiddenBar {
            case .stripOnly:
                result.hidden = pills.map(\.key)
                return result
            case .urgent:
                result.hidden = pills.filter { !$0.urgent }.map(\.key)
                pills = pills.filter(\.urgent)
            case .all:
                break
            }
        }
        if let n = input.notch { blocked.append(n) }
        let gaps = free(width: input.width, blocked: blocked, margin: s.margin)
        guard !pills.isEmpty else { return result }
        guard !gaps.isEmpty else {
            return below(pills, input, s, into: result)
        }
        let mid = input.width / 2
        let middleGap: Int = {
            if let i = gaps.firstIndex(where: { $0.contains(mid) }) { return i }
            let before = gaps.lastIndex { $0.max <= mid }
            let after = gaps.firstIndex { $0.min >= mid }
            switch (before, after) {
            case let (b?, a?): return gaps[a].width >= gaps[b].width ? a : b
            case let (b?, nil): return b
            case let (nil, a?): return a
            default: return 0
            }
        }()
        let home: [Slot: Int] = [.leading: 0, .middle: middleGap, .trailing: gaps.count - 1]
        var spilled: [LayoutPill] = []
        for (gi, gap) in gaps.enumerated() {
            var lists: [Slot: [LayoutPill]] = [:]
            for p in pills where home[s.slot(p.zone)] == gi { lists[s.slot(p.zone), default: []].append(p) }
            if lists.isEmpty { continue }
            let fit = fill(gap, lists, input, s, centerInside: gap.contains(mid), rightOfCenter: gap.min >= mid)
            result.placements += fit.placements
            result.more += fit.more
            spilled += fit.dropped
        }
        if spilled.isEmpty { return result }
        if s.dropBelow && !input.barHidden {
            result.more = []
            return below(spilled, input, s, into: result)
        }
        result.hidden += spilled.map(\.key)
        return result
    }

    static func slotWidth(_ list: [LayoutPill], dropped: Int, forms: [String: PillForm], gap: Double, more: Double) -> Double {
        var n = list.count
        var w = list.reduce(0) { $0 + $1.width(forms[$1.key] ?? .full) }
        if dropped > 0 {
            w += more
            n += 1
        }
        return n == 0 ? 0 : w + gap * Double(n - 1)
    }

    static func fill(_ gap: Span, _ start: [Slot: [LayoutPill]], _ input: LayoutInput, _ s: LayoutSettings, centerInside: Bool, rightOfCenter: Bool)
        -> (placements: [Placement], more: [MorePill], dropped: [LayoutPill]) {
        var lists = start
        var dropped: [Slot: [LayoutPill]] = [:]
        let base: PillForm = startsCompact(input, s) ? .compact : .full
        var forms: [String: PillForm] = [:]
        for slot in Slot.allCases {
            for p in lists[slot] ?? [] { forms[p.key] = p.form(base) }
        }
        var g = s.gap
        func total() -> Double {
            let ws = Slot.allCases.map { slotWidth(lists[$0] ?? [], dropped: dropped[$0]?.count ?? 0, forms: forms, gap: g, more: input.moreWidth) }.filter { $0 > 0 }
            return ws.reduce(0, +) + g * 2 * Double(Swift.max(0, ws.count - 1))
        }
        func everyone() -> [(slot: Slot, index: Int, pill: LayoutPill)] {
            var all: [(slot: Slot, index: Int, pill: LayoutPill)] = []
            for slot in Slot.allCases {
                for (i, p) in (lists[slot] ?? []).enumerated() { all.append((slot, i, p)) }
            }
            return all
        }
        var fits = total() <= gap.width
        if !fits {
            g = Swift.min(minGap, s.gap)
            fits = total() <= gap.width
        }
        if !fits && s.compact != .never {
            for target in [PillForm.compact, PillForm.icon] {
                let waiting = everyone().filter { c in
                    let now = forms[c.pill.key] ?? .full
                    let next = c.pill.form(target)
                    return now < next && c.pill.width(next) < c.pill.width(now)
                }.sorted { a, b in
                    if a.pill.urgent != b.pill.urgent { return !a.pill.urgent }
                    if a.pill.priority != b.pill.priority { return a.pill.priority < b.pill.priority }
                    let sa = a.pill.width(forms[a.pill.key] ?? .full) - a.pill.width(target)
                    let sb = b.pill.width(forms[b.pill.key] ?? .full) - b.pill.width(target)
                    if sa != sb { return sa > sb }
                    if a.slot != b.slot { return Slot.allCases.firstIndex(of: a.slot)! > Slot.allCases.firstIndex(of: b.slot)! }
                    return a.index > b.index
                }
                for c in waiting {
                    forms[c.pill.key] = c.pill.form(target)
                    if total() <= gap.width {
                        fits = true
                        break
                    }
                }
                if fits { break }
            }
        }
        while !fits {
            guard let victim = everyone().min(by: { a, b in
                if a.pill.urgent != b.pill.urgent { return !a.pill.urgent }
                if a.pill.priority != b.pill.priority { return a.pill.priority < b.pill.priority }
                if a.slot != b.slot { return Slot.allCases.firstIndex(of: a.slot)! > Slot.allCases.firstIndex(of: b.slot)! }
                return a.index > b.index
            }) else { break }
            lists[victim.slot]?.remove(at: victim.index)
            dropped[victim.slot, default: []].insert(victim.pill, at: 0)
            fits = total() <= gap.width
        }
        let lost = Slot.allCases.flatMap { dropped[$0] ?? [] }
        if !fits { return ([], [], lost) }
        func width(_ slot: Slot) -> Double {
            slotWidth(lists[slot] ?? [], dropped: dropped[slot]?.count ?? 0, forms: forms, gap: g, more: input.moreWidth)
        }
        let lw = width(.leading), mw = width(.middle), tw = width(.trailing)
        var starts: [Slot: Double] = [.leading: gap.min, .trailing: gap.max - tw]
        let lo = gap.min + (lw > 0 ? lw + g * 2 : 0)
        let hi = gap.max - (tw > 0 ? tw + g * 2 : 0) - mw
        let wanted = centerInside ? input.width / 2 - mw / 2 : (rightOfCenter ? lo : hi)
        starts[.middle] = Swift.max(lo, Swift.min(hi, wanted))
        var placements: [Placement] = []
        var more: [MorePill] = []
        for slot in Slot.allCases {
            var x = starts[slot] ?? gap.min
            for p in lists[slot] ?? [] {
                let form = forms[p.key] ?? .full
                let w = p.width(form)
                placements.append(Placement(key: p.key, x: x, width: w, form: form, row: 0))
                x += w + g
            }
            if let d = dropped[slot], !d.isEmpty {
                more.append(MorePill(slot: slot, count: d.count, x: x, width: input.moreWidth, row: 0, urgent: d.contains(where: \.urgent)))
            }
        }
        return (placements, more, lost)
    }

    static func below(_ pills: [LayoutPill], _ input: LayoutInput, _ s: LayoutSettings, into start: LayoutResult) -> LayoutResult {
        var result = start
        guard s.dropBelow, !input.barHidden else {
            result.hidden += pills.map(\.key)
            return result
        }
        let ordered = pills.enumerated().sorted { a, b in
            if a.element.urgent != b.element.urgent { return a.element.urgent }
            if a.element.priority != b.element.priority { return a.element.priority > b.element.priority }
            return a.offset < b.offset
        }.map(\.element)
        let room = input.width - s.margin * 2
        var kept: [LayoutPill] = []
        var used = 0.0
        var lost: [LayoutPill] = []
        for p in ordered {
            let need = p.full + (kept.isEmpty ? 0 : s.gap)
            if lost.isEmpty && used + need + s.gap + input.moreWidth <= room {
                kept.append(p)
                used += need
            } else {
                lost.append(p)
            }
        }
        let shown = pills.filter { p in kept.contains { $0.key == p.key } }
        var x = input.width - s.margin - used - (lost.isEmpty ? 0 : s.gap + input.moreWidth)
        for p in shown {
            result.placements.append(Placement(key: p.key, x: x, width: p.full, form: .full, row: 1))
            x += p.full + s.gap
        }
        if !lost.isEmpty {
            result.more.append(MorePill(slot: .trailing, count: lost.count, x: x, width: input.moreWidth, row: 1, urgent: lost.contains(where: \.urgent)))
            result.hidden += lost.map(\.key)
        }
        return result
    }
}
