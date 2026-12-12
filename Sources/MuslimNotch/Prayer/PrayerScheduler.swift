import AppKit
import Observation

/// One notch alert tied to a prayer: shortly before the adhan, or at the adhan.
struct PrayerEvent: Equatable {
    enum Kind: Equatable { case before, adhan }
    let kind: Kind
    let prayer: PrayerTime
    let fireDate: Date
}

/// Arms a single wall-clock timer for the next prayer alert. Same no-polling approach
/// as ReminderScheduler: re-armed after each alert, after wake, on clock, time-zone or
/// day changes, and when any prayer setting changes.
final class PrayerScheduler {
    var onEvent: (PrayerEvent) -> Void = { _ in }
    private(set) var nextEvent: PrayerEvent?

    private let store: PrayerStore
    private var settings: AppSettings { store.settings }
    private var timer: DispatchSourceTimer?
    private var observers: [NSObjectProtocol] = []

    init(store: PrayerStore) {
        self.store = store
    }

    func start() {
        let ws = NSWorkspace.shared.notificationCenter
        let nc = NotificationCenter.default
        for (center, name) in [(ws, NSWorkspace.didWakeNotification), (nc, .NSSystemClockDidChange),
                               (nc, .NSCalendarDayChanged), (nc, .NSSystemTimeZoneDidChange)] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.reschedule()
            })
        }
        trackSettings()
        reschedule()
    }

    func reschedule() { reschedule(after: Date()) }

    private func reschedule(after reference: Date) {
        timer?.cancel()
        timer = nil
        guard let event = Self.nextEvent(after: reference, store: store) else {
            nextEvent = nil
            return
        }
        nextEvent = event
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(wallDeadline: .now() + max(0.5, event.fireDate.timeIntervalSinceNow), leeway: .seconds(1))
        t.setEventHandler { [weak self] in self?.fire() }
        t.resume()
        timer = t
    }

    private func fire() {
        guard let event = nextEvent else { return reschedule() }
        if event.fireDate.timeIntervalSinceNow > 0.5 { return reschedule() }   // early wakeup
        // Skip alerts that are long stale (e.g. the Mac slept through them).
        if Date().timeIntervalSince(event.fireDate) < 120 { onEvent(event) }
        reschedule(after: max(Date(), event.fireDate).addingTimeInterval(1))
    }

    static func nextEvent(after now: Date, store: PrayerStore) -> PrayerEvent? {
        let s = store.settings
        guard s.preAdhanAlertEnabled || s.adhanAlertEnabled else { return nil }
        let cal = Calendar.current
        var events: [PrayerEvent] = []
        for offset in 0...1 {
            let day = cal.date(byAdding: .day, value: offset, to: now)!
            for p in store.fivePrayers(day) {
                if s.preAdhanAlertEnabled {
                    let lead = TimeInterval(s.preAdhanMinutes * 60)
                    events.append(PrayerEvent(kind: .before, prayer: p, fireDate: p.date.addingTimeInterval(-lead)))
                }
                if s.adhanAlertEnabled {
                    events.append(PrayerEvent(kind: .adhan, prayer: p, fireDate: p.date))
                }
            }
        }
        return events.filter { $0.fireDate > now }.min { $0.fireDate < $1.fireDate }
    }

    private func trackSettings() {
        withObservationTracking {
            _ = settings.prayerParameters
            _ = settings.preAdhanAlertEnabled
            _ = settings.preAdhanMinutes
            _ = settings.adhanAlertEnabled
        } onChange: { [box = WeakRef(self)] in
            DispatchQueue.main.async {
                box.value?.reschedule()
                box.value?.trackSettings()
            }
        }
    }
}

/// Weak reference that can cross into @Sendable closures; only dereferenced on main.
final class WeakRef<T: AnyObject>: @unchecked Sendable {
    weak var value: T?
    init(_ value: T) { self.value = value }
}
