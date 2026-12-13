import Foundation
import MuslimNotchCore

/// Read-only view of the app's preferences. The extension is sandboxed; its
/// `temporary-exception.shared-preference.read-only` entitlement lets it read the
/// app's defaults domain. Keys and fallbacks mirror AppSettings and AzkarStore.
enum AppData {
    static let appDomain = "com.muslimnotch.app"
    private static var d: UserDefaults { UserDefaults(suiteName: appDomain) ?? .standard }

    // MARK: Prayer times

    static var prayerParameters: PrayerParameters? {
        let d = d
        guard let lat = d.object(forKey: "prayer.latitude") as? Double,
              let lon = d.object(forKey: "prayer.longitude") as? Double else { return nil }
        let adj = (d.array(forKey: "prayer.adjustments") as? [Int]) ?? []
        return PrayerParameters(
            latitude: lat, longitude: lon,
            method: CalculationMethod(rawValue: d.string(forKey: "prayer.calculationMethod") ?? "") ?? .muslimWorldLeague,
            asr: AsrMethod(rawValue: d.string(forKey: "prayer.asrMethod") ?? "") ?? .standard,
            highLatitude: HighLatitudeRule(rawValue: d.string(forKey: "prayer.highLatitudeRule") ?? "") ?? .angleBased,
            adjustments: adj.count == 6 ? adj : [0, 0, 0, 0, 0, 0])
    }

    static var locationName: String { d.string(forKey: "prayer.locationName") ?? "" }
    static var use24Hour: Bool { d.bool(forKey: "prayer.use24Hour") }
    static var minimalColors: Bool { d.bool(forKey: "prayer.minimalColors") }

    // MARK: Azkar

    static var azkar: [Dhikr] {
        if let data = d.data(forKey: "azkar.list"),
           let list = try? JSONDecoder().decode([Dhikr].self, from: data), !list.isEmpty {
            return list
        }
        // AzkarStore.defaults, used until the user edits the list.
        return [
            Dhikr(text: "سبحان الله وبحمده", target: 100),
            Dhikr(text: "استغفر الله العظيم", target: 100),
            Dhikr(text: "لا حول ولا قوة إلا بالله العلي العظيم", target: 33),
        ]
    }

    static var tasbeehEnabled: Bool { d.object(forKey: "azkar.tasbeehEnabled") as? Bool ?? true }

    /// Today's tasbeeh counts (empty if the saved counts are from another day).
    static func todayCounts(now: Date = Date()) -> [UUID: Int] {
        struct SavedCounts: Decodable { var day: String; var counts: [UUID: Int] }
        guard let data = d.data(forKey: "azkar.counts"),
              let saved = try? JSONDecoder().decode(SavedCounts.self, from: data) else { return [:] }
        let c = Calendar.current.dateComponents([.year, .month, .day], from: now)
        return saved.day == "\(c.year!)-\(c.month!)-\(c.day!)" ? saved.counts : [:]
    }
}
