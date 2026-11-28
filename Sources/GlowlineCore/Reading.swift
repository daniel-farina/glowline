import Foundation

public struct Reading: Equatable, Sendable {
    public var id: String
    public var label: String
    public var value: Double?
    public var text: String
    public var unit: String
    public var icon: String
    public var goal: Double?
    public var nature: Nature?
    public var states: [String]?
    public var phrase: String?

    public init(id: String, label: String, value: Double? = nil, text: String, unit: String = "", icon: String = "", goal: Double? = nil,
                nature: Nature? = nil, states: [String]? = nil, phrase: String? = nil) {
        self.id = id
        self.label = label
        self.value = value
        self.text = text
        self.unit = unit
        self.icon = icon
        self.goal = goal
        self.nature = nature
        self.states = states
        self.phrase = phrase
    }
}

public protocol ReadingSource: AnyObject {
    var sourceID: String { get }
    var title: String { get }
    var interval: TimeInterval { get }
    func read() -> [Reading]
}

extension Reading {
    public func pill(source: String, zone: Zone, kind: Kind = .info) -> DataPill {
        let body = phrase ?? [text, label].filter { !$0.isEmpty }.joined(separator: " ")
        return DataPill(source: source, id: id, kind: kind, text: body.isEmpty ? nil : body, zone: zone, metric: id, value: value,
                        unit: unit.isEmpty ? nil : unit, label: label.isEmpty ? nil : label, icon: icon.isEmpty ? nil : icon, goal: goal,
                        nature: nature, states: states)
    }
}
