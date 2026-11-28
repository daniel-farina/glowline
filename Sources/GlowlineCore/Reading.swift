import Foundation

public struct Reading: Equatable, Sendable {
    public var id: String
    public var label: String
    public var value: Double?
    public var text: String
    public var unit: String
    public var icon: String
    public var goal: Double?

    public init(id: String, label: String, value: Double? = nil, text: String, unit: String = "", icon: String = "", goal: Double? = nil) {
        self.id = id
        self.label = label
        self.value = value
        self.text = text
        self.unit = unit
        self.icon = icon
        self.goal = goal
    }
}

public protocol ReadingSource: AnyObject {
    var sourceID: String { get }
    var title: String { get }
    var interval: TimeInterval { get }
    func read() -> [Reading]
}
