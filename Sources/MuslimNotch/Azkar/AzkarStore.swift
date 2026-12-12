import Foundation
import Observation

struct Dhikr: Identifiable, Codable, Hashable {
    var id = UUID()
    var text: String
    /// Optional tasbeeh target (e.g. 33 or 100). nil = no target.
    var target: Int?
}

/// The user's azkar list plus today's tasbeeh counts. Persisted as JSON in UserDefaults.
@Observable
final class AzkarStore {
    private(set) var azkar: [Dhikr] = [] { didSet { saveList() } }
    /// Index shown in the panel right now.
    var currentIndex: Int = 0
    /// Today's counts, keyed by dhikr id. Reset when the calendar day changes.
    private(set) var counts: [UUID: Int] = [:]

    private let d = UserDefaults.standard
    private var countsDay: String = ""
    private var lastShownIndex: Int

    static let defaults: [Dhikr] = [
        Dhikr(text: "سبحان الله وبحمده", target: 100),
        Dhikr(text: "استغفر الله العظيم", target: 100),
        Dhikr(text: "لا حول ولا قوة إلا بالله العلي العظيم", target: 33),
    ]

    init() {
        lastShownIndex = d.object(forKey: K.lastIndex) as? Int ?? -1
        if let data = d.data(forKey: K.list), let list = try? JSONDecoder().decode([Dhikr].self, from: data), !list.isEmpty {
            azkar = list
        } else {
            azkar = Self.defaults
        }
        if let data = d.data(forKey: K.counts),
           let saved = try? JSONDecoder().decode(SavedCounts.self, from: data) {
            countsDay = saved.day
            counts = saved.counts
        }
        resetCountsIfNewDay()
    }

    var current: Dhikr? { azkar.indices.contains(currentIndex) ? azkar[currentIndex] : nil }

    /// Called each time the expanded panel opens for a new reminder.
    func prepareForReminder(mode: AzkarOpenMode, fixedID: UUID?) {
        resetCountsIfNewDay()
        guard !azkar.isEmpty else { return }
        switch mode {
        case .cycle:
            currentIndex = (lastShownIndex + 1) % azkar.count
            lastShownIndex = currentIndex
            d.set(lastShownIndex, forKey: K.lastIndex)
        case .fixed:
            currentIndex = fixedID.flatMap { id in azkar.firstIndex { $0.id == id } } ?? 0
        }
    }

    func step(_ delta: Int) {
        guard !azkar.isEmpty else { return }
        currentIndex = (currentIndex + delta + azkar.count) % azkar.count
    }

    // MARK: Tasbeeh

    func count(for dhikr: Dhikr) -> Int { counts[dhikr.id, default: 0] }

    /// Increments the counter; returns true exactly when the target is reached.
    @discardableResult
    func increment(_ dhikr: Dhikr) -> Bool {
        resetCountsIfNewDay()
        let n = counts[dhikr.id, default: 0] + 1
        counts[dhikr.id] = n
        saveCounts()
        return dhikr.target == n
    }

    func resetCount(_ dhikr: Dhikr) {
        counts[dhikr.id] = 0
        saveCounts()
    }

    func resetCountsIfNewDay() {
        let today = Self.dayKey(Date())
        if countsDay != today {
            countsDay = today
            counts = [:]
            saveCounts()
        }
    }

    // MARK: Editing

    func add(_ text: String = "", target: Int? = nil) -> Dhikr {
        let item = Dhikr(text: text, target: target)
        azkar.append(item)
        return item
    }

    func update(_ dhikr: Dhikr) {
        guard let i = azkar.firstIndex(where: { $0.id == dhikr.id }) else { return }
        azkar[i] = dhikr
    }

    func delete(ids: Set<UUID>) {
        azkar.removeAll { ids.contains($0.id) }
        currentIndex = min(currentIndex, max(0, azkar.count - 1))
    }

    func move(from source: IndexSet, to destination: Int) {
        azkar.move(fromOffsets: source, toOffset: destination)
    }

    func restoreDefaults() {
        azkar = Self.defaults
        currentIndex = 0
    }

    // MARK: Persistence

    private func saveList() {
        if let data = try? JSONEncoder().encode(azkar) { d.set(data, forKey: K.list) }
    }

    private func saveCounts() {
        if let data = try? JSONEncoder().encode(SavedCounts(day: countsDay, counts: counts)) {
            d.set(data, forKey: K.counts)
        }
    }

    private static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(c.year!)-\(c.month!)-\(c.day!)"
    }

    private struct SavedCounts: Codable {
        var day: String
        var counts: [UUID: Int]
    }

    private enum K {
        static let list = "azkar.list"
        static let counts = "azkar.counts"
        static let lastIndex = "azkar.lastShownIndex"
    }
}
