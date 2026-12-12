import SwiftUI

/// Prayer times (Arabic, right-to-left), plain black and white: the next prayer and
/// a live countdown to its adhan, then the five prayers with an icon each.
struct PrayerTabView: View {
    let model: NotchViewModel
    private var store: PrayerStore { model.prayer }

    var body: some View {
        Group {
            if store.hasLocation {
                // Re-evaluated once a second, only while this tab is on screen.
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    PrayerTimesView(store: store, now: ctx.date)
                }
            } else {
                NoLocationView(model: model)
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}

private struct PrayerTimesView: View {
    let store: PrayerStore
    let now: Date

    var body: some View {
        let next = store.next(after: now)
        // After Isha, show tomorrow's times so the row always leads to the next prayer.
        let today = store.fivePrayers(now)
        let shown = today.allSatisfy { $0.date <= now }
            ? store.fivePrayers(Calendar.current.date(byAdding: .day, value: 1, to: now)!)
            : today

        VStack(spacing: 14) {
            // In RTL the first item sits on the right: next prayer name, then the countdown.
            HStack(alignment: .firstTextBaseline) {
                Text(next?.arabicName ?? "—")
                    .font(FontRegistry.azkar(size: 30, bold: true))
                    .contentTransition(.opacity)
                Spacer()
                if let next {
                    Text(PrayerStore.countdown(next.date.timeIntervalSince(now)))
                        .font(.system(size: 30, weight: .semibold, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText(countsDown: true))
                        .environment(\.layoutDirection, .leftToRight)
                        .accessibilityLabel("Time remaining \(Int(next.date.timeIntervalSince(now) / 60)) minutes")
                }
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 6)

            // The five prayers, Fajr on the right.
            HStack(spacing: 4) {
                ForEach(shown) { p in
                    PrayerColumn(time: p, timeText: store.timeString(p.date, withPeriod: false),
                                 isNext: p.date == next?.date,
                                 isPast: p.date <= now)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct PrayerColumn: View {
    let time: PrayerTime
    let timeText: String
    let isNext: Bool
    let isPast: Bool

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: time.prayer.symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(time.prayer.tint)
                .frame(height: 22)
            Text(time.arabicName)
                .font(FontRegistry.azkar(size: 14, bold: isNext))
            Text(timeText)
                .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
        }
        .foregroundStyle(Color.white)
        .opacity(isPast && !isNext ? 0.45 : 1)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(isNext ? 0.5 : 0), lineWidth: 1)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(isNext ? 0.1 : 0)))
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(time.prayer.englishName) \(time.date.formatted(date: .omitted, time: .shortened))\(isNext ? ", next" : "")")
    }
}

private struct NoLocationView: View {
    let model: NotchViewModel

    var body: some View {
        let store = model.prayer
        VStack(spacing: 10) {
            Image(systemName: "location.circle.fill")
                .font(.system(size: 30))
                .foregroundStyle(Theme.gold)
            Text("حدّد موقعك لعرض مواقيت الصلاة")
                .font(FontRegistry.azkar(size: 16, bold: true))
            HStack(spacing: 10) {
                Button {
                    store.detectLocation()
                } label: {
                    Label("تحديد الموقع تلقائيًا", systemImage: "location.fill")
                        .font(FontRegistry.azkar(size: 13, bold: true))
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Capsule().fill(Theme.gold))
                        .foregroundStyle(.black)
                }
                .buttonStyle(.plain)
                Button {
                    model.openSettings()
                } label: {
                    Text("اختيار مدينة")
                        .font(FontRegistry.azkar(size: 13))
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Capsule().stroke(Theme.secondary))
                }
                .buttonStyle(.plain)
            }
            switch store.locationState {
            case .locating:
                ProgressView().controlSize(.small)
            case .failed(let message):
                Text(message).font(.caption).foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                    .environment(\.layoutDirection, .leftToRight)
            case .idle:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
