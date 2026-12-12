import Foundation
import Observation

enum DefaultTab: String, CaseIterable, Identifiable {
    case azkar, quran, prayer, alternate
    var id: String { rawValue }
    var title: String {
        switch self {
        case .azkar: "Azkar"
        case .quran: "Quran"
        case .prayer: "Prayer times"
        case .alternate: "Alternate Azkar / Quran"
        }
    }
}

enum PanelTab: String, CaseIterable, Identifiable {
    case azkar, quran, prayer
    var id: String { rawValue }
}

enum AzkarOpenMode: String, CaseIterable, Identifiable {
    case cycle, fixed
    var id: String { rawValue }
}

/// Which display hosts the notch overlay.
enum DisplayChoice: Equatable {
    case automatic          // built-in display with a notch, else the main screen
    case main               // whatever screen currently has the menu bar focus
    case specific(UInt32)   // CGDirectDisplayID

    var storageValue: String {
        switch self {
        case .automatic: "auto"
        case .main: "main"
        case .specific(let id): "id:\(id)"
        }
    }

    init(storageValue: String) {
        if storageValue == "main" { self = .main }
        else if storageValue.hasPrefix("id:"), let id = UInt32(storageValue.dropFirst(3)) { self = .specific(id) }
        else { self = .automatic }
    }
}

/// All user preferences. `@Observable` so SwiftUI views and the scheduler react to
/// changes; every property writes through to UserDefaults in `didSet`.
/// (`@AppStorage` only works inside views, so a model object is used instead.)
@Observable
final class AppSettings {
    private let d = UserDefaults.standard

    // MARK: Reminder schedule
    var intervalMinutes: Int { didSet { d.set(intervalMinutes, forKey: K.interval) } }
    var alignToClock: Bool { didSet { d.set(alignToClock, forKey: K.align) } }
    var activeHoursEnabled: Bool { didSet { d.set(activeHoursEnabled, forKey: K.activeHoursEnabled) } }
    /// Minutes since midnight.
    var activeStartMinute: Int { didSet { d.set(activeStartMinute, forKey: K.activeStart) } }
    var activeEndMinute: Int { didSet { d.set(activeEndMinute, forKey: K.activeEnd) } }
    /// Calendar weekday numbers (1 = Sunday … 7 = Saturday).
    var activeWeekdays: Set<Int> { didSet { d.set(Array(activeWeekdays).sorted(), forKey: K.weekdays) } }
    var pausedUntil: Date? { didSet { d.set(pausedUntil, forKey: K.pausedUntil) } }

    // MARK: Notch behaviour
    var hoverDelay: Double { didSet { d.set(hoverDelay, forKey: K.hoverDelay) } }
    var autoDismissSeconds: Double { didSet { d.set(autoDismissSeconds, forKey: K.autoDismiss) } }
    var soundEnabled: Bool { didSet { d.set(soundEnabled, forKey: K.sound) } }
    var soundName: String { didSet { d.set(soundName, forKey: K.soundName) } }
    var respectFocus: Bool { didSet { d.set(respectFocus, forKey: K.respectFocus) } }
    var skipWhenFullScreen: Bool { didSet { d.set(skipWhenFullScreen, forKey: K.skipFullScreen) } }
    var display: DisplayChoice { didSet { d.set(display.storageValue, forKey: K.display) } }
    var defaultTab: DefaultTab { didSet { d.set(defaultTab.rawValue, forKey: K.defaultTab) } }
    var lastOpenedTab: PanelTab { didSet { d.set(lastOpenedTab.rawValue, forKey: K.lastTab) } }
    /// Opt-in: lets the panel take keyboard input while the pointer is over it.
    var arrowKeysWhileHovering: Bool { didSet { d.set(arrowKeysWhileHovering, forKey: K.arrowKeys) } }

    // MARK: Azkar
    var tasbeehEnabled: Bool { didSet { d.set(tasbeehEnabled, forKey: K.tasbeeh) } }
    var azkarOpenMode: AzkarOpenMode { didSet { d.set(azkarOpenMode.rawValue, forKey: K.openMode) } }
    var fixedDhikrID: UUID? { didSet { d.set(fixedDhikrID?.uuidString, forKey: K.fixedDhikr) } }

    // MARK: Prayer times
    /// nil until the user sets a location (detected or chosen).
    var prayerLatitude: Double? { didSet { d.set(prayerLatitude, forKey: K.prayerLat) } }
    var prayerLongitude: Double? { didSet { d.set(prayerLongitude, forKey: K.prayerLon) } }
    var prayerLocationName: String { didSet { d.set(prayerLocationName, forKey: K.prayerPlace) } }
    var calculationMethod: CalculationMethod { didSet { d.set(calculationMethod.rawValue, forKey: K.calcMethod) } }
    var asrMethod: AsrMethod { didSet { d.set(asrMethod.rawValue, forKey: K.asrMethod) } }
    var highLatitudeRule: HighLatitudeRule { didSet { d.set(highLatitudeRule.rawValue, forKey: K.highLat) } }
    /// Minutes added per prayer, indexed by `Prayer.rawValue`.
    var prayerAdjustments: [Int] { didSet { d.set(prayerAdjustments, forKey: K.adjustments) } }
    var preAdhanAlertEnabled: Bool { didSet { d.set(preAdhanAlertEnabled, forKey: K.preAdhan) } }
    var preAdhanMinutes: Int { didSet { d.set(preAdhanMinutes, forKey: K.preAdhanMinutes) } }
    var adhanAlertEnabled: Bool { didSet { d.set(adhanAlertEnabled, forKey: K.adhanAlert) } }
    var prayerSoundEnabled: Bool { didSet { d.set(prayerSoundEnabled, forKey: K.prayerSound) } }
    var prayerUse24Hour: Bool { didSet { d.set(prayerUse24Hour, forKey: K.prayer24h) } }
    /// Icons white, with only the current prayer in colour.
    var prayerMinimalColors: Bool { didSet { d.set(prayerMinimalColors, forKey: K.prayerMinimal) } }

    var prayerParameters: PrayerParameters? {
        guard let prayerLatitude, let prayerLongitude else { return nil }
        return PrayerParameters(latitude: prayerLatitude, longitude: prayerLongitude,
                                method: calculationMethod, asr: asrMethod,
                                highLatitude: highLatitudeRule, adjustments: prayerAdjustments)
    }

    // MARK: Quran
    var quranFontSize: Double { didSet { d.set(quranFontSize, forKey: K.quranFont) } }
    var showAyahNumbers: Bool { didSet { d.set(showAyahNumbers, forKey: K.ayahNumbers) } }

    init() {
        d.register(defaults: [
            K.interval: 60, K.align: true,
            K.activeHoursEnabled: false, K.activeStart: 8 * 60, K.activeEnd: 23 * 60,
            K.weekdays: [1, 2, 3, 4, 5, 6, 7],
            K.hoverDelay: 2.0, K.autoDismiss: 60.0,
            K.sound: false, K.soundName: "Tink",
            K.respectFocus: true, K.skipFullScreen: true,
            K.display: "auto", K.defaultTab: DefaultTab.azkar.rawValue, K.lastTab: PanelTab.quran.rawValue,
            K.arrowKeys: false,
            K.tasbeeh: true, K.openMode: AzkarOpenMode.cycle.rawValue,
            K.quranFont: 26.0, K.ayahNumbers: true,
            K.prayerPlace: "", K.calcMethod: CalculationMethod.muslimWorldLeague.rawValue,
            K.asrMethod: AsrMethod.standard.rawValue, K.highLat: HighLatitudeRule.angleBased.rawValue,
            K.adjustments: [0, 0, 0, 0, 0, 0],
            K.preAdhan: true, K.preAdhanMinutes: 15, K.adhanAlert: true,
            K.prayerSound: false, K.prayer24h: false, K.prayerMinimal: false,
        ])
        intervalMinutes = max(1, d.integer(forKey: K.interval))
        alignToClock = d.bool(forKey: K.align)
        activeHoursEnabled = d.bool(forKey: K.activeHoursEnabled)
        activeStartMinute = d.integer(forKey: K.activeStart)
        activeEndMinute = d.integer(forKey: K.activeEnd)
        activeWeekdays = Set((d.array(forKey: K.weekdays) as? [Int]) ?? Array(1...7))
        pausedUntil = d.object(forKey: K.pausedUntil) as? Date
        hoverDelay = d.double(forKey: K.hoverDelay)
        autoDismissSeconds = d.double(forKey: K.autoDismiss)
        soundEnabled = d.bool(forKey: K.sound)
        soundName = d.string(forKey: K.soundName) ?? "Tink"
        respectFocus = d.bool(forKey: K.respectFocus)
        skipWhenFullScreen = d.bool(forKey: K.skipFullScreen)
        display = DisplayChoice(storageValue: d.string(forKey: K.display) ?? "auto")
        defaultTab = DefaultTab(rawValue: d.string(forKey: K.defaultTab) ?? "") ?? .azkar
        lastOpenedTab = PanelTab(rawValue: d.string(forKey: K.lastTab) ?? "") ?? .quran
        arrowKeysWhileHovering = d.bool(forKey: K.arrowKeys)
        tasbeehEnabled = d.bool(forKey: K.tasbeeh)
        azkarOpenMode = AzkarOpenMode(rawValue: d.string(forKey: K.openMode) ?? "") ?? .cycle
        fixedDhikrID = d.string(forKey: K.fixedDhikr).flatMap(UUID.init(uuidString:))
        quranFontSize = d.double(forKey: K.quranFont)
        showAyahNumbers = d.bool(forKey: K.ayahNumbers)
        prayerLatitude = d.object(forKey: K.prayerLat) as? Double
        prayerLongitude = d.object(forKey: K.prayerLon) as? Double
        prayerLocationName = d.string(forKey: K.prayerPlace) ?? ""
        calculationMethod = CalculationMethod(rawValue: d.string(forKey: K.calcMethod) ?? "") ?? .muslimWorldLeague
        asrMethod = AsrMethod(rawValue: d.string(forKey: K.asrMethod) ?? "") ?? .standard
        highLatitudeRule = HighLatitudeRule(rawValue: d.string(forKey: K.highLat) ?? "") ?? .angleBased
        let adj = (d.array(forKey: K.adjustments) as? [Int]) ?? []
        prayerAdjustments = adj.count == 6 ? adj : [0, 0, 0, 0, 0, 0]
        preAdhanAlertEnabled = d.bool(forKey: K.preAdhan)
        preAdhanMinutes = max(1, d.integer(forKey: K.preAdhanMinutes))
        adhanAlertEnabled = d.bool(forKey: K.adhanAlert)
        prayerSoundEnabled = d.bool(forKey: K.prayerSound)
        prayerUse24Hour = d.bool(forKey: K.prayer24h)
        prayerMinimalColors = d.bool(forKey: K.prayerMinimal)
    }

    var isPaused: Bool {
        guard let pausedUntil else { return false }
        return pausedUntil > Date()
    }

    /// The tab the expanded panel should open on for this reminder.
    func tabForNextOpen() -> PanelTab {
        switch defaultTab {
        case .azkar: return .azkar
        case .quran: return .quran
        case .prayer: return .prayer
        case .alternate:
            let next: PanelTab = lastOpenedTab == .azkar ? .quran : .azkar
            lastOpenedTab = next
            return next
        }
    }

    private enum K {
        static let interval = "reminder.intervalMinutes"
        static let align = "reminder.alignToClock"
        static let activeHoursEnabled = "reminder.activeHoursEnabled"
        static let activeStart = "reminder.activeStartMinute"
        static let activeEnd = "reminder.activeEndMinute"
        static let weekdays = "reminder.activeWeekdays"
        static let pausedUntil = "reminder.pausedUntil"
        static let hoverDelay = "notch.hoverDelay"
        static let autoDismiss = "notch.autoDismissSeconds"
        static let sound = "notch.soundEnabled"
        static let soundName = "notch.soundName"
        static let respectFocus = "notch.respectFocus"
        static let skipFullScreen = "notch.skipWhenFullScreen"
        static let display = "notch.display"
        static let defaultTab = "panel.defaultTab"
        static let lastTab = "panel.lastOpenedTab"
        static let arrowKeys = "panel.arrowKeysWhileHovering"
        static let tasbeeh = "azkar.tasbeehEnabled"
        static let openMode = "azkar.openMode"
        static let fixedDhikr = "azkar.fixedDhikrID"
        static let quranFont = "quran.fontSize"
        static let ayahNumbers = "quran.showAyahNumbers"
        static let prayerLat = "prayer.latitude"
        static let prayerLon = "prayer.longitude"
        static let prayerPlace = "prayer.locationName"
        static let calcMethod = "prayer.calculationMethod"
        static let asrMethod = "prayer.asrMethod"
        static let highLat = "prayer.highLatitudeRule"
        static let adjustments = "prayer.adjustments"
        static let preAdhan = "prayer.preAdhanAlert"
        static let preAdhanMinutes = "prayer.preAdhanMinutes"
        static let adhanAlert = "prayer.adhanAlert"
        static let prayerSound = "prayer.soundEnabled"
        static let prayer24h = "prayer.use24Hour"
        static let prayerMinimal = "prayer.minimalColors"
    }
}
