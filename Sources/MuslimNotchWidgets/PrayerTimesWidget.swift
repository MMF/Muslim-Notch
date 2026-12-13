import MuslimNotchCore
import SwiftUI
import WidgetKit

struct PrayerSlot: Hashable {
    let prayer: Prayer
    let date: Date
    var arabicName: String { prayer.arabicName(on: date) }
}

struct PrayerEntry: TimelineEntry {
    let date: Date
    /// nil until a location is set in the app.
    let schedule: Schedule?

    struct Schedule {
        /// The five prayers shown in the row (tomorrow's once today's Isha has passed).
        let shown: [PrayerSlot]
        let next: PrayerSlot
        /// Share of the time between the previous and the next adhan that has passed.
        let progress: Double
        let locationName: String
        let use24Hour: Bool
        let minimalColors: Bool
    }
}

struct PrayerProvider: TimelineProvider {
    func placeholder(in context: Context) -> PrayerEntry { Self.sample(at: Date()) }

    func getSnapshot(in context: Context, completion: @escaping (PrayerEntry) -> Void) {
        let now = Date()
        completion(Self.entry(at: now) ?? Self.sample(at: now))
    }

    /// Entries at each adhan, so the highlighted prayer moves on time, and every 10
    /// minutes for the progress bar, over the next 12 hours. The countdown text updates
    /// by itself.
    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) {
        let now = Date()
        guard let params = AppData.prayerParameters else {
            return completion(Timeline(entries: [PrayerEntry(date: now, schedule: nil)], policy: .never))
        }
        let cal = Calendar.current
        let end = now.addingTimeInterval(12 * 3600)
        let step: TimeInterval = 600
        let ticks = (1...72).map { Date(timeIntervalSinceReferenceDate:
            ((now.timeIntervalSinceReferenceDate / step).rounded(.down) + Double($0)) * step) }
        let adhans = (0...1).flatMap { Self.five(cal.date(byAdding: .day, value: $0, to: now)!, params) }
            .map(\.date)
        let dates = Set(ticks + adhans).filter { $0 > now && $0 <= end }.sorted()
        let entries = ([now] + dates).compactMap { Self.entry(at: $0, params: params) }
        completion(Timeline(entries: entries, policy: .after(end)))
    }

    static func entry(at now: Date, params: PrayerParameters? = AppData.prayerParameters) -> PrayerEntry? {
        guard let params else { return PrayerEntry(date: now, schedule: nil) }
        let cal = Calendar.current
        let yesterday = cal.date(byAdding: .day, value: -1, to: now)!
        let tomorrow = cal.date(byAdding: .day, value: 1, to: now)!
        let today = five(now, params)
        let upcoming = five(tomorrow, params)
        guard let next = (today + upcoming).first(where: { $0.date > now }) else { return nil }
        let previous = (five(yesterday, params) + today).last { $0.date <= now }
        return PrayerEntry(date: now, schedule: .init(
            shown: today.contains { $0.date > now } ? today : upcoming,
            next: next, progress: progress(from: previous?.date, to: next.date, at: now),
            locationName: AppData.locationName,
            use24Hour: AppData.use24Hour, minimalColors: AppData.minimalColors))
    }

    private static func progress(from start: Date?, to end: Date, at now: Date) -> Double {
        guard let start, end > start else { return 0 }
        return min(max(now.timeIntervalSince(start) / end.timeIntervalSince(start), 0), 1)
    }

    private static func five(_ day: Date, _ params: PrayerParameters) -> [PrayerSlot] {
        let times = PrayerCalculator.times(for: day, params)
        return Prayer.five.compactMap { p in times[p].map { PrayerSlot(prayer: p, date: $0) } }
    }

    /// Gallery preview: Cairo.
    static func sample(at now: Date) -> PrayerEntry {
        let params = PrayerParameters(latitude: 30.0444, longitude: 31.2357, method: .egyptian,
                                      asr: .standard, highLatitude: .angleBased, adjustments: [0, 0, 0, 0, 0, 0])
        guard let e = entry(at: now, params: params), let s = e.schedule else { return PrayerEntry(date: now, schedule: nil) }
        return PrayerEntry(date: now, schedule: .init(shown: s.shown, next: s.next, progress: s.progress,
                                                     locationName: "القاهرة", use24Hour: false, minimalColors: false))
    }
}

struct PrayerTimesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PrayerTimes", provider: PrayerProvider()) { entry in
            PrayerWidgetView(entry: entry)
        }
        .configurationDisplayName("Prayer Times")
        .description("The next prayer with a live countdown, and today's times.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: Views

struct PrayerWidgetView: View {
    let entry: PrayerEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let s = entry.schedule {
                if family == .systemSmall {
                    SmallPrayerView(s: s)
                } else {
                    MediumPrayerView(s: s)
                }
            } else {
                NoLocationView()
            }
        }
        .foregroundStyle(.white)
        .environment(\.locale, WidgetStyle.arabicLocale)
        .containerBackground(for: .widget) {
            WidgetStyle.background(tint: entry.schedule?.next.prayer.color ?? WidgetStyle.gold)
        }
        .widgetURL(URL(string: "muslimnotch://prayer"))
    }
}

/// "٥:٠٥ ص" (or "١٧:٠٥" in 24-hour mode), as in the panel.
private func timeText(_ date: Date, use24Hour: Bool, withPeriod: Bool = true) -> String {
    let f = DateFormatter()
    f.locale = WidgetStyle.arabicLocale
    f.dateFormat = use24Hour ? "H:mm" : (withPeriod ? "h:mm a" : "h:mm")
    return f.string(from: date)
}

// The widget views lay out right-to-left by hand (right-hand items last in an HStack)
// rather than setting layoutDirection: the widget gallery's host crashed placing a
// mirrored widget. Arabic text still runs right-to-left on its own.

/// A timer Text has no fixed ideal width: always give it a bounded frame (never
/// `.fixedSize`).
private struct Countdown: View {
    let s: PrayerEntry.Schedule
    let size: CGFloat
    let alignment: TextAlignment

    var body: some View {
        Text(s.next.date, style: .timer)
            .font(.system(size: size, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(s.next.prayer.color)
            .widgetAccentable()
            .multilineTextAlignment(alignment)
            .lineLimit(1)
    }
}

/// Time elapsed since the previous adhan, filling from the right. Fixed sizes and plain
/// shapes only (no GeometryReader, ProgressView or scale effects); the timeline's
/// 10-minute entries move it along.
private struct Elapsed: View {
    let s: PrayerEntry.Schedule
    let width: CGFloat

    var body: some View {
        ZStack(alignment: .trailing) {
            Capsule().fill(WidgetStyle.faint)
                .frame(width: width, height: 3)
            Capsule().fill(s.next.prayer.color)
                .frame(width: max(3, width * s.progress), height: 3)
                .widgetAccentable()
        }
        .frame(width: width, height: 3)
        .accessibilityHidden(true)
    }
}

private struct SmallPrayerView: View {
    let s: PrayerEntry.Schedule

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack {
                Text(s.locationName)
                    .font(WidgetStyle.amiri(11))
                    .foregroundStyle(WidgetStyle.secondary)
                    .lineLimit(1)
                Spacer()
                Image(systemName: s.next.prayer.symbol)
                    .font(.system(size: 18, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(s.next.prayer.color)
                    .widgetAccentable()
            }
            Spacer(minLength: 0)
            Text(s.next.arabicName)
                .font(WidgetStyle.amiri(26, bold: true))
                .lineLimit(1)
            Text(timeText(s.next.date, use24Hour: s.use24Hour))
                .font(.system(size: 13, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(WidgetStyle.secondary)
            Countdown(s: s, size: 24, alignment: .trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Elapsed(s: s, width: 130)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Next prayer \(s.next.prayer.englishName) at \(s.next.date.formatted(date: .omitted, time: .shortened))")
    }
}

private struct MediumPrayerView: View {
    let s: PrayerEntry.Schedule

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Countdown(s: s, size: 22, alignment: .leading)
                        .frame(width: 110, alignment: .leading)
                    Elapsed(s: s, width: 110)
                }
                Spacer()
                Text(s.next.arabicName)
                    .font(WidgetStyle.amiri(24, bold: true))
                    .lineLimit(1)
            }
            // Fajr on the right.
            HStack(spacing: 3) {
                ForEach(s.shown.reversed(), id: \.self) { p in
                    PrayerColumn(slot: p, time: timeText(p.date, use24Hour: s.use24Hour, withPeriod: false),
                                 isNext: p.date == s.next.date, minimalColors: s.minimalColors)
                }
            }
        }
    }
}

private struct PrayerColumn: View {
    let slot: PrayerSlot
    let time: String
    let isNext: Bool
    let minimalColors: Bool

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: slot.prayer.symbol)
                .font(.system(size: 14, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(minimalColors && !isNext ? Color.white.opacity(0.7) : slot.prayer.color)
                .frame(height: 18)
            Text(slot.arabicName)
                .font(WidgetStyle.amiri(12, bold: isNext))
                .lineLimit(1)
            Text(time)
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .opacity(isNext ? 1 : 0.55)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .background {
            if isNext {
                let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                shape.fill(slot.prayer.color.opacity(0.15))
                    .overlay(shape.strokeBorder(slot.prayer.color.opacity(0.4), lineWidth: 1))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(slot.prayer.englishName) \(slot.date.formatted(date: .omitted, time: .shortened))\(isNext ? ", next" : "")")
    }
}

private struct NoLocationView: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "location.circle.fill")
                .font(.system(size: 26))
                .foregroundStyle(WidgetStyle.gold)
            Text("حدّد موقعك في إعدادات التطبيق لعرض مواقيت الصلاة")
                .font(WidgetStyle.amiri(13, bold: true))
                .multilineTextAlignment(.center)
        }
    }
}
