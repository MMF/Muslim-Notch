import Foundation

/// One dhikr in the user's list. Stored as JSON in the app's UserDefaults
/// ("azkar.list"), which the widget extension also reads.
public struct Dhikr: Identifiable, Codable, Hashable {
    public var id = UUID()
    public var text: String
    /// Optional tasbeeh target (e.g. 33 or 100). nil = no target.
    public var target: Int?

    public init(id: UUID = UUID(), text: String, target: Int? = nil) {
        self.id = id
        self.text = text
        self.target = target
    }
}
