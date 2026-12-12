import Foundation

/// The app was first released as "Muslim Azkar" (bundle id com.muslimazkar.notch).
/// On first launch under the new id, copy the old preferences across once so settings,
/// the azkar list, today's counts and the Quran reading position are kept.
enum LegacyDefaultsMigration {
    private static let legacyDomain = "com.muslimazkar.notch"
    private static let doneKey = "migration.fromMuslimAzkar"

    static func run() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: doneKey) else { return }
        if let old = defaults.persistentDomain(forName: legacyDomain) {
            for (key, value) in old where defaults.object(forKey: key) == nil {
                defaults.set(value, forKey: key)
            }
        }
        defaults.set(true, forKey: doneKey)
    }
}
