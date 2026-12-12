import CoreLocation
import Foundation
import Observation

/// A prayer and its time on a particular day.
struct PrayerTime: Identifiable, Equatable {
    let prayer: Prayer
    let date: Date
    var id: String { "\(prayer.rawValue)-\(date.timeIntervalSince1970)" }
    var arabicName: String { prayer.arabicName(on: date) }
}

/// Today's prayer times, Arabic formatting, the Hijri date, and one-shot location detection.
@Observable
final class PrayerStore: NSObject, CLLocationManagerDelegate {
    let settings: AppSettings

    /// Status of the last "detect my location" request, for the UI.
    enum LocationState: Equatable { case idle, locating, failed(String) }
    private(set) var locationState: LocationState = .idle

    @ObservationIgnored private var manager: CLLocationManager?
    @ObservationIgnored private let geocoder = CLGeocoder()

    init(settings: AppSettings) {
        self.settings = settings
    }

    var hasLocation: Bool { settings.prayerParameters != nil }

    // MARK: Times

    /// The six times (incl. sunrise) for the calendar day containing `date`.
    func day(_ date: Date) -> [PrayerTime] {
        guard let params = settings.prayerParameters else { return [] }
        let times = PrayerCalculator.times(for: date, params)
        return Prayer.allCases.compactMap { p in times[p].map { PrayerTime(prayer: p, date: $0) } }
    }

    /// The five prayers (no sunrise) for the day containing `date`.
    func fivePrayers(_ date: Date) -> [PrayerTime] {
        day(date).filter { $0.prayer != .sunrise }
    }

    /// The first of the five prayers strictly after `now` (rolls over to tomorrow's Fajr).
    func next(after now: Date) -> PrayerTime? {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: now)!
        return (fivePrayers(now) + fivePrayers(tomorrow)).first { $0.date > now }
    }

    /// The prayer whose time is current at `now` (the last one that has started).
    func current(at now: Date) -> PrayerTime? {
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now)!
        return (fivePrayers(yesterday) + fivePrayers(now)).last { $0.date <= now }
    }

    // MARK: Arabic formatting

    private static let arabic = Locale(identifier: "ar_EG@numbers=arab")

    /// "٥:٠٥ ص" (or "١٧:٠٥" in 24-hour mode).
    func timeString(_ date: Date, withPeriod: Bool = true) -> String {
        let f = DateFormatter()
        f.locale = Self.arabic
        f.dateFormat = settings.prayerUse24Hour ? "H:mm" : (withPeriod ? "h:mm a" : "h:mm")
        return f.string(from: date)
    }

    /// Countdown "٢:١٣:٠٥" (or "١٣:٠٥" under an hour).
    static func countdown(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded(.up)))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        let text = h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
        return ArabicNumerals.convertDigits(text)
    }

    /// Human countdown in words, e.g. "ساعة و ١٢ دقيقة".
    static func remainingWords(_ interval: TimeInterval) -> String {
        let minutes = max(0, Int((interval / 60).rounded(.up)))
        let h = minutes / 60, m = minutes % 60
        let mm = "\(ArabicNumerals.string(m)) د"
        if h == 0 { return mm }
        let hh = "\(ArabicNumerals.string(h)) س"
        return m == 0 ? hh : "\(hh) \(mm)"
    }

    /// "٣ رجب ١٤٤٨ هـ" using Umm al-Qura, shifted by the user's Hijri adjustment.
    func hijriString(_ date: Date) -> String {
        let shifted = Calendar.current.date(byAdding: .day, value: settings.hijriOffsetDays, to: date) ?? date
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .islamicUmmAlQura)
        f.locale = Self.arabic
        f.dateFormat = "d MMMM y"
        return f.string(from: shifted) + " هـ"
    }

    // MARK: Location

    /// Asks Location Services once for the current position, then names it.
    func detectLocation() {
        let m = manager ?? CLLocationManager()
        m.delegate = self
        m.desiredAccuracy = kCLLocationAccuracyKilometer
        manager = m
        locationState = .locating
        switch m.authorizationStatus {
        case .notDetermined: m.requestWhenInUseAuthorization()   // continues in the delegate
        case .denied, .restricted:
            locationState = .failed("Location access is off. Allow it in System Settings › Privacy & Security › Location Services, or choose a city.")
        default: m.requestLocation()
        }
    }

    func setLocation(latitude: Double, longitude: Double, name: String) {
        settings.prayerLatitude = latitude
        settings.prayerLongitude = longitude
        settings.prayerLocationName = name
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard locationState == .locating else { return }
        switch manager.authorizationStatus {
        case .authorized, .authorizedAlways: manager.requestLocation()
        case .denied, .restricted:
            locationState = .failed("Location access was denied. Choose a city instead.")
        default: break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        let lat = loc.coordinate.latitude, lon = loc.coordinate.longitude
        setLocation(latitude: lat, longitude: lon, name: String(format: "%.3f, %.3f", lat, lon))
        locationState = .idle
        // Naming the place needs the network; coordinates are enough if it fails.
        geocoder.reverseGeocodeLocation(loc, preferredLocale: Locale(identifier: "ar")) { [weak self] marks, _ in
            guard let self, let mark = marks?.first else { return }
            let name = [mark.locality, mark.country].compactMap { $0 }.joined(separator: "، ")
            if !name.isEmpty, self.settings.prayerLatitude == lat { self.settings.prayerLocationName = name }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        locationState = .failed("Could not find your location (\(error.localizedDescription)). Choose a city instead.")
    }
}

/// Major cities for picking a location without Location Services, with the method
/// commonly used there.
struct CityPreset: Identifiable, Hashable {
    let arabic: String
    let english: String
    let latitude: Double
    let longitude: Double
    let method: CalculationMethod
    var id: String { english }

    static let all: [CityPreset] = [
        .init(arabic: "مكة المكرمة", english: "Makkah", latitude: 21.4225, longitude: 39.8262, method: .ummAlQura),
        .init(arabic: "المدينة المنورة", english: "Madinah", latitude: 24.4672, longitude: 39.6111, method: .ummAlQura),
        .init(arabic: "الرياض", english: "Riyadh", latitude: 24.7136, longitude: 46.6753, method: .ummAlQura),
        .init(arabic: "جدة", english: "Jeddah", latitude: 21.4858, longitude: 39.1925, method: .ummAlQura),
        .init(arabic: "دبي", english: "Dubai", latitude: 25.2048, longitude: 55.2708, method: .dubai),
        .init(arabic: "أبوظبي", english: "Abu Dhabi", latitude: 24.4539, longitude: 54.3773, method: .dubai),
        .init(arabic: "الدوحة", english: "Doha", latitude: 25.2854, longitude: 51.5310, method: .qatar),
        .init(arabic: "الكويت", english: "Kuwait City", latitude: 29.3759, longitude: 47.9774, method: .kuwait),
        .init(arabic: "المنامة", english: "Manama", latitude: 26.2285, longitude: 50.5860, method: .ummAlQura),
        .init(arabic: "مسقط", english: "Muscat", latitude: 23.5880, longitude: 58.3829, method: .muslimWorldLeague),
        .init(arabic: "القاهرة", english: "Cairo", latitude: 30.0444, longitude: 31.2357, method: .egyptian),
        .init(arabic: "الإسكندرية", english: "Alexandria", latitude: 31.2001, longitude: 29.9187, method: .egyptian),
        .init(arabic: "عمّان", english: "Amman", latitude: 31.9454, longitude: 35.9284, method: .jordan),
        .init(arabic: "القدس", english: "Jerusalem", latitude: 31.7683, longitude: 35.2137, method: .muslimWorldLeague),
        .init(arabic: "بيروت", english: "Beirut", latitude: 33.8938, longitude: 35.5018, method: .muslimWorldLeague),
        .init(arabic: "دمشق", english: "Damascus", latitude: 33.5138, longitude: 36.2765, method: .muslimWorldLeague),
        .init(arabic: "بغداد", english: "Baghdad", latitude: 33.3152, longitude: 44.3661, method: .muslimWorldLeague),
        .init(arabic: "الخرطوم", english: "Khartoum", latitude: 15.5007, longitude: 32.5599, method: .egyptian),
        .init(arabic: "طرابلس", english: "Tripoli", latitude: 32.8872, longitude: 13.1913, method: .egyptian),
        .init(arabic: "تونس", english: "Tunis", latitude: 36.8065, longitude: 10.1815, method: .muslimWorldLeague),
        .init(arabic: "الجزائر", english: "Algiers", latitude: 36.7538, longitude: 3.0588, method: .muslimWorldLeague),
        .init(arabic: "الدار البيضاء", english: "Casablanca", latitude: 33.5731, longitude: -7.5898, method: .morocco),
        .init(arabic: "إسطنبول", english: "Istanbul", latitude: 41.0082, longitude: 28.9784, method: .turkey),
        .init(arabic: "كراتشي", english: "Karachi", latitude: 24.8607, longitude: 67.0011, method: .karachi),
        .init(arabic: "جاكرتا", english: "Jakarta", latitude: -6.2088, longitude: 106.8456, method: .singapore),
        .init(arabic: "كوالالمبور", english: "Kuala Lumpur", latitude: 3.1390, longitude: 101.6869, method: .singapore),
        .init(arabic: "لندن", english: "London", latitude: 51.5074, longitude: -0.1278, method: .muslimWorldLeague),
        .init(arabic: "باريس", english: "Paris", latitude: 48.8566, longitude: 2.3522, method: .france),
        .init(arabic: "برلين", english: "Berlin", latitude: 52.5200, longitude: 13.4050, method: .muslimWorldLeague),
        .init(arabic: "نيويورك", english: "New York", latitude: 40.7128, longitude: -74.0060, method: .isna),
        .init(arabic: "تورونتو", english: "Toronto", latitude: 43.6532, longitude: -79.3832, method: .isna),
    ]
}
