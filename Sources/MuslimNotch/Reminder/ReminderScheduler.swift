import AppKit
import Observation

/// Fires reminders at the configured interval. No polling: a single DispatchSourceTimer
/// is armed for the exact next fire date (wall-clock deadline, so time spent asleep
/// counts), and re-armed after each fire, after wake, clock/day changes, and whenever
/// a schedule setting changes.
@Observable
final class ReminderScheduler {
    private(set) var nextFireDate: Date?
    @ObservationIgnored var onFire: () -> Void = {}

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private var timer: DispatchSourceTimer?
    @ObservationIgnored private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    @ObservationIgnored private(set) var screenLocked = false

    init(settings: AppSettings) {
        self.settings = settings
    }

    func start() {
        let ws = NSWorkspace.shared.notificationCenter
        let nc = NotificationCenter.default
        let dnc = DistributedNotificationCenter.default()
        observe(ws, NSWorkspace.didWakeNotification) { $0.reschedule() }
        observe(ws, NSWorkspace.screensDidWakeNotification) { $0.reschedule() }
        observe(nc, .NSSystemClockDidChange) { $0.reschedule() }
        observe(nc, .NSCalendarDayChanged) { $0.reschedule() }
        observe(nc, .NSSystemTimeZoneDidChange) { $0.reschedule() }
        observe(dnc, Notification.Name("com.apple.screenIsLocked")) { $0.screenLocked = true }
        observe(dnc, Notification.Name("com.apple.screenIsUnlocked")) { $0.screenLocked = false }
        observe(ws, NSWorkspace.willSleepNotification) { $0.cancelTimer() }
        trackSettings()
        reschedule()
    }

    func reschedule() { reschedule(from: Date()) }

    private func reschedule(from reference: Date) {
        cancelTimer()
        guard let date = Self.nextFireDate(after: reference, settings: settings) else {
            nextFireDate = nil
            return
        }
        nextFireDate = date
        let t = DispatchSource.makeTimerSource(queue: .main)
        // wallDeadline (not deadline) keeps counting while the Mac sleeps.
        t.schedule(wallDeadline: .now() + max(0.5, date.timeIntervalSinceNow), leeway: .seconds(1))
        t.setEventHandler { [weak self] in self?.fire() }
        t.resume()
        timer = t
    }

    private func fire() {
        cancelTimer()
        let target = nextFireDate ?? Date()
        // Guard against early wakeups: re-arm for the remainder instead of firing.
        if target.timeIntervalSinceNow > 0.5 {
            reschedule()
            return
        }
        if !screenLocked { onFire() }
        // Compute the next date from *past* this target so a boundary is never hit twice.
        reschedule(from: max(Date(), target).addingTimeInterval(1))
    }

    private func cancelTimer() {
        timer?.cancel()
        timer = nil
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping (ReminderScheduler) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            action(self)
        }
        observers.append((center, token))
    }

    /// Re-arms the timer whenever any schedule-related setting changes.
    private func trackSettings() {
        withObservationTracking {
            _ = settings.intervalMinutes
            _ = settings.alignToClock
            _ = settings.activeHoursEnabled
            _ = settings.activeStartMinute
            _ = settings.activeEndMinute
            _ = settings.activeWeekdays
            _ = settings.pausedUntil
        } onChange: { [box = WeakBox(self)] in
            // onChange is @Sendable and may run off the main thread; hop back first.
            DispatchQueue.main.async {
                box.value?.reschedule()
                box.value?.trackSettings()
            }
        }
    }

    // MARK: - Pure scheduling logic

    static func nextFireDate(after now: Date, settings s: AppSettings, calendar cal: Calendar = .current) -> Date? {
        guard !s.activeWeekdays.isEmpty else { return nil }
        let interval = TimeInterval(max(1, s.intervalMinutes) * 60)
        let pausedUntil = s.pausedUntil.flatMap { $0 > now ? $0 : nil }

        var candidate: Date
        if let pausedUntil {
            // Resume exactly when the pause ends (or on the first boundary from then).
            candidate = s.alignToClock
                ? alignedBoundary(after: pausedUntil, intervalMinutes: s.intervalMinutes, strictly: false, cal)
                : pausedUntil
        } else if s.alignToClock {
            candidate = alignedBoundary(after: now, intervalMinutes: s.intervalMinutes, strictly: true, cal)
        } else {
            candidate = now.addingTimeInterval(interval)
        }

        for _ in 0..<64 {
            if isAllowed(candidate, s, cal) { return candidate }
            guard let start = nextActiveStart(after: candidate, s, cal) else { return nil }
            candidate = s.alignToClock
                ? alignedBoundary(after: start, intervalMinutes: s.intervalMinutes, strictly: false, cal)
                : start
        }
        return nil
    }

    /// Next multiple of the interval counted from local midnight ("on the hour" for 60).
    private static func alignedBoundary(after date: Date, intervalMinutes: Int, strictly: Bool, _ cal: Calendar) -> Date {
        let dayStart = cal.startOfDay(for: date)
        let step = TimeInterval(max(1, intervalMinutes) * 60)
        let elapsed = date.timeIntervalSince(dayStart)
        var k = (elapsed / step).rounded(.down)
        if strictly || k * step < elapsed - 0.5 { k += 1 }
        let boundary = dayStart.addingTimeInterval(k * step)
        // Do not carry a partial interval across midnight: restart at the next midnight.
        let nextDay = cal.date(byAdding: .day, value: 1, to: dayStart)!
        return boundary > nextDay ? nextDay : boundary
    }

    static func isAllowed(_ date: Date, _ s: AppSettings, _ cal: Calendar) -> Bool {
        guard s.activeWeekdays.contains(cal.component(.weekday, from: date)) else { return false }
        guard s.activeHoursEnabled else { return true }
        let c = cal.dateComponents([.hour, .minute], from: date)
        let m = c.hour! * 60 + c.minute!
        let start = s.activeStartMinute, end = s.activeEndMinute
        if start == end { return true }
        // Inclusive at both ends, so "08:00–23:00" still reminds at 23:00.
        return start < end ? (m >= start && m <= end) : (m >= start || m <= end) // overnight window
    }

    private static func nextActiveStart(after date: Date, _ s: AppSettings, _ cal: Calendar) -> Date? {
        let startMinute = s.activeHoursEnabled ? s.activeStartMinute : 0
        let today = cal.startOfDay(for: date)
        for offset in 0...8 {
            guard let day = cal.date(byAdding: .day, value: offset, to: today),
                  let start = cal.date(byAdding: .minute, value: startMinute, to: day)
            else { continue }
            if start > date, s.activeWeekdays.contains(cal.component(.weekday, from: start)) {
                return start
            }
        }
        return nil
    }
}

/// Weak reference that can cross into @Sendable closures. Only dereferenced on the main queue.
private final class WeakBox<T: AnyObject>: @unchecked Sendable {
    weak var value: T?
    init(_ value: T) { self.value = value }
}
