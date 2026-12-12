import SwiftUI

/// Prayer times card (Arabic, right-to-left): next prayer with a live countdown,
/// the Hijri date, the sun's path through the day, and the five prayers with icons.
struct PrayerTabView: View {
    let model: NotchViewModel
    private var store: PrayerStore { model.prayer }

    var body: some View {
        Group {
            if store.hasLocation {
                // Re-evaluated once a second, only while this tab is on screen.
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    PrayerCard(store: store, now: ctx.date)
                }
            } else {
                NoLocationView(model: model)
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}

private struct PrayerCard: View {
    let store: PrayerStore
    let now: Date

    var body: some View {
        let today = store.fivePrayers(now)
        let all = store.day(now)
        let next = store.next(after: now)
        let current = store.current(at: now)

        VStack(spacing: 2) {
            // Header. In RTL the first item sits on the right.
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("الصلاة القادمة")
                        .font(FontRegistry.azkar(size: 12))
                        .foregroundStyle(Theme.secondary)
                    Text(next?.arabicName ?? "—")
                        .font(FontRegistry.azkar(size: 28, bold: true))
                        .foregroundStyle(Theme.text)
                        .contentTransition(.opacity)
                }
                Spacer(minLength: 4)
                VStack(spacing: 1) {
                    Text(store.hijriString(now))
                        .font(FontRegistry.azkar(size: 12))
                        .foregroundStyle(Theme.secondary)
                    if let sunrise = all.first(where: { $0.prayer == .sunrise }) {
                        Label {
                            Text("الشروق " + store.timeString(sunrise.date))
                        } icon: {
                            Image(systemName: "sunrise.fill").foregroundStyle(Theme.gold.opacity(0.8))
                        }
                        .font(FontRegistry.azkar(size: 11))
                        .foregroundStyle(Theme.secondary.opacity(0.9))
                    }
                }
                .padding(.top, 2)
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 0) {
                    if let next {
                        Text(PrayerStore.countdown(next.date.timeIntervalSince(now)))
                            .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Theme.text)
                            .contentTransition(.numericText(countsDown: true))
                            .environment(\.layoutDirection, .leftToRight)
                        Text("الأذان الساعة " + store.timeString(next.date))
                            .font(FontRegistry.azkar(size: 11))
                            .foregroundStyle(Theme.secondary)
                    }
                }
            }

            DayArc(progress: dayProgress(today), isNight: isNight(all))
                .frame(minHeight: 30, maxHeight: .infinity)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                // Drawn in absolute coordinates; RTL would mirror the marker but not the path.
                .environment(\.layoutDirection, .leftToRight)

            // The five prayers, Fajr on the right.
            HStack(spacing: 4) {
                ForEach(today) { p in
                    PrayerColumn(time: p, timeText: store.timeString(p.date, withPeriod: false),
                                 isNext: p.prayer == next?.prayer,
                                 isCurrent: p.prayer == current?.prayer && p.prayer != next?.prayer,
                                 isPast: p.date <= now && p.prayer != current?.prayer)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 6)
        .frame(maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.03, green: 0.13, blue: 0.15),
                                              Color(red: 0.04, green: 0.24, blue: 0.20)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .accessibilityElement(children: .contain)
    }

    /// 0 at Fajr, 1 at Isha (clamped outside that span).
    private func dayProgress(_ today: [PrayerTime]) -> Double {
        guard let fajr = today.first?.date, let isha = today.last?.date, isha > fajr else { return 0 }
        return min(max(now.timeIntervalSince(fajr) / isha.timeIntervalSince(fajr), 0), 1)
    }

    private func isNight(_ all: [PrayerTime]) -> Bool {
        guard let sunrise = all.first(where: { $0.prayer == .sunrise })?.date,
              let maghrib = all.first(where: { $0.prayer == .maghrib })?.date else { return true }
        return now < sunrise || now >= maghrib
    }
}

/// The sun's path from Fajr (right) to Isha (left): solid behind the marker, dotted ahead.
private struct DayArc: View {
    let progress: Double
    let isNight: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            // Quadratic curve; drawn right-to-left so trimming from 0 covers elapsed time.
            let start = CGPoint(x: w, y: h - 2), end = CGPoint(x: 0, y: h - 2)
            let control = CGPoint(x: w / 2, y: -h * 0.55)
            let path = Path { p in p.move(to: start); p.addQuadCurve(to: end, control: control) }
            let t = progress
            let marker = CGPoint(
                x: pow(1 - t, 2) * start.x + 2 * (1 - t) * t * control.x + t * t * end.x,
                y: pow(1 - t, 2) * start.y + 2 * (1 - t) * t * control.y + t * t * end.y)

            ZStack {
                path.stroke(Theme.secondary.opacity(0.45),
                            style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 6]))
                path.trim(from: 0, to: t)
                    .stroke(Theme.gold, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                ZStack {
                    Circle().fill(Theme.gold).frame(width: 20, height: 20)
                        .shadow(color: Theme.gold.opacity(0.6), radius: 6)
                    Image(systemName: isNight ? "moon.fill" : "sun.max.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color(red: 0.04, green: 0.2, blue: 0.18))
                }
                .position(marker)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct PrayerColumn: View {
    let time: PrayerTime
    let timeText: String
    let isNext: Bool
    let isCurrent: Bool
    let isPast: Bool

    var body: some View {
        VStack(spacing: 1) {
            Image(systemName: time.prayer.symbol)
                .font(.system(size: 16, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Theme.gold)
                .frame(height: 20)
            Text(time.arabicName)
                .font(FontRegistry.azkar(size: 13, bold: isNext))
                .foregroundStyle(isNext ? Theme.text : Theme.text.opacity(0.85))
            Text(timeText)
                .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.text)
        }
        .opacity(isPast ? 0.55 : 1)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.white.opacity(isNext ? 0.16 : (isCurrent ? 0.06 : 0)))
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
