import Foundation

extension RuleSet {
    static func mergeMap<V: Equatable>(base: [String: V], mine: [String: V], disk: [String: V]) -> [String: V] {
        var out = disk
        for key in Set(base.keys).union(mine.keys) where mine[key] != base[key] {
            out[key] = mine[key]
        }
        return out
    }

    static func mergeList<T: Equatable>(base: [T], mine: [T], disk: [T], key: (T) -> String) -> [T] {
        let baseBy = Dictionary(base.map { (key($0), $0) }, uniquingKeysWith: { a, _ in a })
        let mineBy = Dictionary(mine.map { (key($0), $0) }, uniquingKeysWith: { a, _ in a })
        let diskKeys = Set(disk.map(key))
        var out: [T] = []
        for item in disk {
            let k = key(item)
            if baseBy[k] != nil && mineBy[k] == nil { continue }
            if let m = mineBy[k], m != baseBy[k] {
                out.append(m)
            } else {
                out.append(item)
            }
        }
        for item in mine {
            let k = key(item)
            if diskKeys.contains(k) { continue }
            if baseBy[k] == nil || item != baseBy[k] { out.append(item) }
        }
        let baseOrder = base.map(key).filter { mineBy[$0] != nil }
        let mineOrder = mine.map(key).filter { baseBy[$0] != nil }
        if baseOrder != mineOrder {
            let rank = Dictionary(mine.map(key).enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
            let moved = out.enumerated().filter { rank[key($0.element)] != nil }
            let slots = moved.map(\.offset)
            let sorted = moved.map(\.element).sorted { (rank[key($0)] ?? 0) < (rank[key($1)] ?? 0) }
            for (slot, item) in zip(slots, sorted) { out[slot] = item }
        }
        return out
    }

    public static func merged(base: RuleSet, mine: RuleSet, disk: RuleSet) -> RuleSet {
        if mine == base { return disk }
        if disk == base { return mine }
        var out = disk
        out.sources = mergeMap(base: base.sources, mine: mine.sources, disk: disk.sources)
        out.goals = mergeMap(base: base.goals, mine: mine.goals, disk: disk.goals)
        out.rules = mergeList(base: base.rules, mine: mine.rules, disk: disk.rules) { $0.id }
        out.pills = mergeList(base: base.pills, mine: mine.pills, disk: disk.pills) { Pill.key($0.source, $0.id) }
        if mine.quietHours != base.quietHours { out.quietHours = mine.quietHours }
        var seen = Set(disk.seeded)
        for s in mine.seeded where !seen.contains(s) {
            out.seeded.append(s)
            seen.insert(s)
        }
        return out
    }
}
