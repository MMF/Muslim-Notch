import MuslimNotchCore
import SwiftUI
import WidgetKit

struct AzkarEntry: TimelineEntry {
    let date: Date
    let dhikr: Dhikr?
    /// Today's tasbeeh count for this dhikr; nil when the tasbeeh counter is off.
    let count: Int?
}

/// Moves through the user's azkar list, one dhikr every half hour.
struct AzkarProvider: TimelineProvider {
    static let step: TimeInterval = 30 * 60

    func placeholder(in context: Context) -> AzkarEntry {
        AzkarEntry(date: Date(), dhikr: Dhikr(text: "سبحان الله وبحمده", target: 100), count: 33)
    }

    func getSnapshot(in context: Context, completion: @escaping (AzkarEntry) -> Void) {
        let list = AppData.azkar
        completion(entry(at: Date(), list: list, counts: AppData.todayCounts()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AzkarEntry>) -> Void) {
        let now = Date()
        let list = AppData.azkar
        let counts = AppData.todayCounts(now: now)
        // Aligned to the clock (:00 and :30) so every widget shows the same dhikr.
        let slot = (now.timeIntervalSinceReferenceDate / Self.step).rounded(.down) * Self.step
        let changes = (1...24).map { Date(timeIntervalSinceReferenceDate: slot + Double($0) * Self.step) }
        // Counts belong to today: stop at midnight, when they reset.
        let midnight = Calendar.current.startOfDay(for: now).addingTimeInterval(86_400)
        let dates = [now] + changes.filter { $0 < midnight }
        let entries = dates.map { entry(at: $0, list: list, counts: $0 < midnight ? counts : [:]) }
        completion(Timeline(entries: entries, policy: .after(min(changes.last!, midnight))))
    }

    private func entry(at date: Date, list: [Dhikr], counts: [UUID: Int]) -> AzkarEntry {
        guard !list.isEmpty else { return AzkarEntry(date: date, dhikr: nil, count: nil) }
        let index = Int((date.timeIntervalSinceReferenceDate / Self.step).rounded(.down)) % list.count
        let dhikr = list[index]
        return AzkarEntry(date: date, dhikr: dhikr, count: AppData.tasbeehEnabled ? counts[dhikr.id, default: 0] : nil)
    }
}

struct AzkarWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Azkar", provider: AzkarProvider()) { entry in
            AzkarWidgetView(entry: entry)
        }
        .configurationDisplayName("Azkar")
        .description("A dhikr from your list, changing every half hour, with today's tasbeeh count.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct AzkarWidgetView: View {
    let entry: AzkarEntry
    @Environment(\.widgetFamily) private var family

    private var textSize: CGFloat {
        switch family {
        case .systemSmall: 22
        case .systemLarge: 40
        default: 30
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Spacer()
                Text("ذِكر")
                    .font(WidgetStyle.amiri(12, bold: true))
                    .foregroundStyle(WidgetStyle.secondary)
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(WidgetStyle.gold)
                    .widgetAccentable()
            }
            Spacer(minLength: 0)
            if let dhikr = entry.dhikr {
                Text(dhikr.text)
                    .font(WidgetStyle.amiri(textSize, bold: true))
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .minimumScaleFactor(0.4)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(dhikr.text)
            } else {
                Text("أضف أذكارك من الإعدادات")
                    .font(WidgetStyle.amiri(14))
                    .foregroundStyle(WidgetStyle.secondary)
            }
            Spacer(minLength: 0)
            if let dhikr = entry.dhikr, let count = entry.count {
                Counter(count: count, target: dhikr.target)
            }
        }
        .foregroundStyle(.white)
        .containerBackground(for: .widget) { WidgetStyle.background(tint: WidgetStyle.gold) }
        .widgetURL(URL(string: "muslimnotch://azkar"))
    }
}

/// "٣٣ / ١٠٠" with a bar filling right-to-left, as in the panel.
private struct Counter: View {
    let count: Int
    let target: Int?

    var body: some View {
        let done = target.map { count >= $0 } ?? false
        HStack(spacing: 6) {
            if let target {
                Capsule().fill(WidgetStyle.faint)
                    .frame(width: 70, height: 4)
                    .overlay(alignment: .trailing) {
                        Capsule().fill(done ? WidgetStyle.gold : WidgetStyle.mint)
                            .frame(width: 70 * CGFloat(min(count, target)) / CGFloat(max(target, 1)), height: 4)
                    }
                    .widgetAccentable()
            }
            Text(target.map { "\(ArabicNumerals.string(count)) / \(ArabicNumerals.string($0))" } ?? ArabicNumerals.string(count))
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(done ? WidgetStyle.gold : WidgetStyle.secondary)
            if done {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(WidgetStyle.gold)
                    .font(.system(size: 11))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(target.map { "Counted \(count) of \($0) today" } ?? "Counted \(count) today")
    }
}
