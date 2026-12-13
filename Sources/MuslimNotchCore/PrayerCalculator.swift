import Foundation
import SwiftUI

/// The five daily prayers plus sunrise (shown for reference, never alerted).
public enum Prayer: Int, CaseIterable, Identifiable, Codable {
    case fajr, sunrise, dhuhr, asr, maghrib, isha
    public var id: Int { rawValue }

    public static let five: [Prayer] = [.fajr, .dhuhr, .asr, .maghrib, .isha]

    public func arabicName(on date: Date = Date(), calendar: Calendar = .current) -> String {
        switch self {
        case .fajr: "الفجر"
        case .sunrise: "الشروق"
        // Friday noon prayer is Jumu'ah.
        case .dhuhr: calendar.component(.weekday, from: date) == 6 ? "الجمعة" : "الظهر"
        case .asr: "العصر"
        case .maghrib: "المغرب"
        case .isha: "العشاء"
        }
    }

    public var englishName: String {
        switch self {
        case .fajr: "Fajr"
        case .sunrise: "Sunrise"
        case .dhuhr: "Dhuhr"
        case .asr: "Asr"
        case .maghrib: "Maghrib"
        case .isha: "Isha"
        }
    }

    /// Follows the sky through the day: cool at dawn, bright at midday, warm at sunset,
    /// cool again at night.
    public var color: Color {
        switch self {
        case .fajr: Color(hex: 0xA5B4FC)      // dawn lavender
        case .sunrise: Color(hex: 0xFFC48A)   // soft peach (settings list only)
        case .dhuhr: Color(hex: 0xFFD60A)     // bright gold
        case .asr: Color(hex: 0xFFA94D)       // warm amber
        case .maghrib: Color(hex: 0xFF7A6B)   // sunset coral
        case .isha: Color(hex: 0x8B9CFF)      // moonlight indigo
        }
    }

    /// Fajr is before sunrise, so it gets a hazy sun rather than a rising one,
    /// keeping it clearly different from Maghrib's sun on the horizon.
    public var symbol: String {
        switch self {
        case .fajr: "sun.haze.fill"
        case .sunrise: "sunrise.fill"
        case .dhuhr: "sun.max.fill"
        case .asr: "sun.min.fill"
        case .maghrib: "sun.horizon.fill"
        case .isha: "moon.stars.fill"
        }
    }
}

public enum CalculationMethod: String, CaseIterable, Identifiable, Codable {
    case muslimWorldLeague, egyptian, ummAlQura, karachi, isna, dubai, kuwait, qatar,
         singapore, turkey, jordan, morocco, france, russia
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .muslimWorldLeague: "Muslim World League"
        case .egyptian: "Egyptian General Authority of Survey"
        case .ummAlQura: "Umm al-Qura, Makkah"
        case .karachi: "University of Islamic Sciences, Karachi"
        case .isna: "Islamic Society of North America"
        case .dubai: "Dubai / Gulf region"
        case .kuwait: "Kuwait"
        case .qatar: "Qatar"
        case .singapore: "Singapore / Malaysia / Indonesia"
        case .turkey: "Diyanet, Turkey"
        case .jordan: "Jordan"
        case .morocco: "Morocco"
        case .france: "UOIF, France"
        case .russia: "Spiritual Administration of Muslims of Russia"
        }
    }

    /// Fajr angle, and Isha as an angle or as fixed minutes after Maghrib.
    public var fajrAngle: Double {
        switch self {
        case .muslimWorldLeague: 18
        case .egyptian: 19.5
        case .ummAlQura: 18.5
        case .karachi: 18
        case .isna: 15
        case .dubai: 18.2
        case .kuwait: 18
        case .qatar: 18
        case .singapore: 20
        case .turkey: 18
        case .jordan: 18
        case .morocco: 19
        case .france: 12
        case .russia: 16
        }
    }

    public enum Isha { case angle(Double), minutes(Double) }

    public var isha: Isha {
        switch self {
        case .muslimWorldLeague: .angle(17)
        case .egyptian: .angle(17.5)
        case .ummAlQura: .minutes(90)
        case .karachi: .angle(18)
        case .isna: .angle(15)
        case .dubai: .angle(18.2)
        case .kuwait: .angle(17.5)
        case .qatar: .minutes(90)
        case .singapore: .angle(18)
        case .turkey: .angle(17)
        case .jordan: .angle(18)
        case .morocco: .angle(17)
        case .france: .angle(12)
        case .russia: .angle(15)
        }
    }
}

public enum AsrMethod: String, CaseIterable, Identifiable, Codable {
    case standard, hanafi
    public var id: String { rawValue }
    public var title: String { self == .standard ? "Standard (Shafi'i, Maliki, Hanbali)" : "Hanafi" }
    public var shadowFactor: Double { self == .standard ? 1 : 2 }
}

public enum HighLatitudeRule: String, CaseIterable, Identifiable, Codable {
    case angleBased, middleOfNight, seventhOfNight
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .angleBased: "Angle-based"
        case .middleOfNight: "Middle of the night"
        case .seventhOfNight: "One-seventh of the night"
        }
    }
}

public struct PrayerParameters: Equatable {
    public var latitude: Double
    public var longitude: Double
    public var method: CalculationMethod
    public var asr: AsrMethod
    public var highLatitude: HighLatitudeRule
    /// Minutes added to each time, indexed by `Prayer.rawValue`.
    public var adjustments: [Int]

    public init(latitude: Double, longitude: Double, method: CalculationMethod, asr: AsrMethod,
                highLatitude: HighLatitudeRule, adjustments: [Int]) {
        self.latitude = latitude
        self.longitude = longitude
        self.method = method
        self.asr = asr
        self.highLatitude = highLatitude
        self.adjustments = adjustments
    }
}

/// Astronomical prayer-time calculation (same model as PrayTimes.org / the `adhan`
/// libraries): solar declination and equation of time from the Julian date, then the
/// hour angle at which the sun reaches each prayer's altitude. Fully offline.
public enum PrayerCalculator {

    /// All six times for the local calendar day containing `date`.
    public static func times(for date: Date, _ p: PrayerParameters, calendar cal: Calendar = .current) -> [Prayer: Date] {
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        let (y, m, d) = (comps.year!, comps.month!, comps.day!)
        let dayStart = cal.startOfDay(for: date)
        let tz = Double(cal.timeZone.secondsFromGMT(for: dayStart.addingTimeInterval(12 * 3600))) / 3600
        let jDate = julian(y, m, d) - p.longitude / (15 * 24)
        let lat = p.latitude

        // Day-portion estimates, then one refinement pass using the first result.
        var t: [Double] = [5, 6, 12, 13, 18, 18, 18]   // fajr, sunrise, dhuhr, asr, sunset, maghrib, isha
        for _ in 0..<2 {
            let portion = t.map { $0 / 24 }
            t = [
                sunAngleTime(p.method.fajrAngle, portion[0], jDate, lat, ccw: true),
                sunAngleTime(0.833, portion[1], jDate, lat, ccw: true),
                midDay(portion[2], jDate),
                asrTime(p.asr.shadowFactor, portion[3], jDate, lat),
                sunAngleTime(0.833, portion[4], jDate, lat, ccw: false),
                sunAngleTime(0.833, portion[5], jDate, lat, ccw: false),
                {
                    if case .angle(let a) = p.method.isha { return sunAngleTime(a, portion[6], jDate, lat, ccw: false) }
                    return 18
                }(),
            ]
        }

        // Local clock time.
        t = t.map { $0 + tz - p.longitude / 15 }
        var fajr = t[0], sunrise = t[1], dhuhr = t[2], asr = t[3], sunset = t[4], isha = t[6]
        let maghrib = sunset
        if case .minutes(let mins) = p.method.isha { isha = maghrib + mins / 60 }

        // High latitudes: when the sun never gets low enough, cap Fajr/Isha to a
        // portion of the night.
        let night = fixHour(sunrise - sunset)
        func portion(_ angle: Double) -> Double {
            switch p.highLatitude {
            case .angleBased: angle / 60 * night
            case .middleOfNight: night / 2
            case .seventhOfNight: night / 7
            }
        }
        let fajrPortion = portion(p.method.fajrAngle)
        if fajr.isNaN || fixHour(sunrise - fajr) > fajrPortion { fajr = sunrise - fajrPortion }
        if case .angle(let a) = p.method.isha {
            let ishaPortion = portion(a)
            if isha.isNaN || fixHour(isha - sunset) > ishaPortion { isha = sunset + ishaPortion }
        }
        if dhuhr.isNaN { dhuhr = 12 }
        if asr.isNaN { asr = dhuhr + 3 }

        let hours: [Prayer: Double] = [.fajr: fajr, .sunrise: sunrise, .dhuhr: dhuhr,
                                       .asr: asr, .maghrib: maghrib, .isha: isha]
        var result: [Prayer: Date] = [:]
        for (prayer, h) in hours where h.isFinite {
            let adj = p.adjustments.indices.contains(prayer.rawValue) ? p.adjustments[prayer.rawValue] : 0
            // Round to the nearest minute.
            let minutes = (h * 60).rounded() + Double(adj)
            result[prayer] = dayStart.addingTimeInterval(minutes * 60)
        }
        return result
    }

    // MARK: Astronomy

    private static func julian(_ year: Int, _ month: Int, _ day: Int) -> Double {
        var y = year, m = month
        if m <= 2 { y -= 1; m += 12 }
        let a = floor(Double(y) / 100)
        let b = 2 - a + floor(a / 4)
        return floor(365.25 * Double(y + 4716)) + floor(30.6001 * Double(m + 1)) + Double(day) + b - 1524.5
    }

    private static func sunPosition(_ jd: Double) -> (declination: Double, equation: Double) {
        let d = jd - 2451545.0
        let g = fixAngle(357.529 + 0.98560028 * d)
        let q = fixAngle(280.459 + 0.98564736 * d)
        let l = fixAngle(q + 1.915 * dsin(g) + 0.020 * dsin(2 * g))
        let e = 23.439 - 0.00000036 * d
        let ra = darctan2(dcos(e) * dsin(l), dcos(l)) / 15
        let eqt = q / 15 - fixHour(ra)
        let decl = darcsin(dsin(e) * dsin(l))
        return (decl, eqt)
    }

    private static func midDay(_ t: Double, _ jDate: Double) -> Double {
        fixHour(12 - sunPosition(jDate + t).equation)
    }

    private static func sunAngleTime(_ angle: Double, _ t: Double, _ jDate: Double, _ lat: Double, ccw: Bool) -> Double {
        let decl = sunPosition(jDate + t).declination
        let noon = midDay(t, jDate)
        let cosH = (-dsin(angle) - dsin(decl) * dsin(lat)) / (dcos(decl) * dcos(lat))
        guard cosH >= -1, cosH <= 1 else { return .nan }
        let h = darccos(cosH) / 15
        return noon + (ccw ? -h : h)
    }

    private static func asrTime(_ factor: Double, _ t: Double, _ jDate: Double, _ lat: Double) -> Double {
        let decl = sunPosition(jDate + t).declination
        let angle = -darccot(factor + dtan(abs(lat - decl)))
        return sunAngleTime(angle, t, jDate, lat, ccw: false)
    }

    // Degree-based trigonometry.
    private static func dsin(_ d: Double) -> Double { sin(d * .pi / 180) }
    private static func dcos(_ d: Double) -> Double { cos(d * .pi / 180) }
    private static func dtan(_ d: Double) -> Double { tan(d * .pi / 180) }
    private static func darcsin(_ x: Double) -> Double { asin(x) * 180 / .pi }
    private static func darccos(_ x: Double) -> Double { acos(x) * 180 / .pi }
    private static func darctan2(_ y: Double, _ x: Double) -> Double { atan2(y, x) * 180 / .pi }
    private static func darccot(_ x: Double) -> Double { atan(1 / x) * 180 / .pi }
    private static func fixAngle(_ a: Double) -> Double { let r = a.truncatingRemainder(dividingBy: 360); return r < 0 ? r + 360 : r }
    private static func fixHour(_ a: Double) -> Double { let r = a.truncatingRemainder(dividingBy: 24); return r < 0 ? r + 24 : r }
}
