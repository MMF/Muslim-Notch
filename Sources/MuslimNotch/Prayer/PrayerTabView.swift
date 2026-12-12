import SwiftUI

/// Prayer times (Arabic, right-to-left) on black: the next prayer and a live countdown
/// to its adhan, then the five prayers. Colours follow the sky through the day.
struct PrayerTabView: View {
    let model: NotchViewModel
    private var store: PrayerStore { model.prayer }

    var body: some View {
        Group {
            if store.hasLocation {
                // Re-evaluated once a second, only while this tab is on screen.
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    PrayerTimesView(store: store, now: DebugSnapshots.nowOverride ?? ctx.date)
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
    @Namespace private var highlightSpace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let next = store.next(after: now)
        let previous = store.current(at: now)
        // After Isha, show tomorrow's times so the row always leads to the next prayer.
        let today = store.fivePrayers(now)
        let shown = today.allSatisfy { $0.date <= now }
            ? store.fivePrayers(Calendar.current.date(byAdding: .day, value: 1, to: now)!)
            : today
        let accent = next?.prayer.color ?? .white
        let minimal = store.settings.prayerMinimalColors

        VStack(spacing: 14) {
            // In RTL the first item sits on the right: next prayer name, then the countdown.
            HStack(alignment: .firstTextBaseline) {
                Text(next?.arabicName ?? "—")
                    .font(FontRegistry.azkar(size: 30, bold: true))
                    .foregroundStyle(Color.white)
                    .contentTransition(.opacity)
                Spacer()
                if let next {
                    VStack(spacing: 5) {
                        Text(PrayerStore.countdown(next.date.timeIntervalSince(now)))
                            .font(.system(size: 30, weight: .semibold, design: .rounded).monospacedDigit())
                            .foregroundStyle(accent)
                            .contentTransition(.numericText(countsDown: true))
                            .environment(\.layoutDirection, .leftToRight)
                            .accessibilityLabel("Time remaining \(Int(next.date.timeIntervalSince(now) / 60)) minutes")
                        // Time elapsed between the previous and the next prayer.
                        ElapsedBar(progress: elapsed(from: previous?.date, to: next.date), color: accent)
                            .frame(height: 3)
                            .accessibilityHidden(true)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, 6)
            .animation(colorAnimation, value: next?.prayer)

            // The five prayers, Fajr on the right.
            HStack(spacing: 4) {
                ForEach(shown) { p in
                    let isNext = p.date == next?.date
                    PrayerColumn(time: p, timeText: store.timeString(p.date, withPeriod: false),
                                 isNext: isNext, minimalColors: minimal)
                        .background {
                            if isNext { highlight(p.prayer.color) }
                        }
                }
            }
            .animation(highlightAnimation, value: next?.date)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The active card's highlight in its prayer's colour. It slides to the new card when
    /// the prayer changes (matchedGeometryEffect); under Reduce Motion it just fades.
    @ViewBuilder private func highlight(_ color: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let card = shape.fill(color.opacity(0.15))
            .overlay(shape.strokeBorder(color.opacity(0.4), lineWidth: 1))
        if reduceMotion {
            card.transition(.opacity)
        } else {
            card.matchedGeometryEffect(id: "highlight", in: highlightSpace)
        }
    }

    private var highlightAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.3) : .spring(response: 0.55, dampingFraction: 0.82)
    }

    private var colorAnimation: Animation { .easeInOut(duration: reduceMotion ? 0.3 : 0.6) }

    private func elapsed(from start: Date?, to end: Date) -> Double {
        guard let start, end > start else { return 0 }
        return min(max(now.timeIntervalSince(start) / end.timeIntervalSince(start), 0), 1)
    }
}

/// Thin rounded progress bar, filling right-to-left like the rest of the Arabic UI.
private struct ElapsedBar: View {
    let progress: Double
    let color: Color

    var body: some View {
        GeometryReader { g in
            Capsule().fill(Color.white.opacity(0.12))
                .overlay(alignment: .leading) {      // .leading is the right edge in RTL
                    Capsule().fill(color).frame(width: g.size.width * progress)
                }
        }
    }
}

private struct PrayerColumn: View {
    let time: PrayerTime
    let timeText: String
    let isNext: Bool
    let minimalColors: Bool

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: time.prayer.symbol)
                .font(.system(size: 17, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(minimalColors && !isNext ? Color.white.opacity(0.7) : time.prayer.color)
                .frame(height: 22)
            Text(time.arabicName)
                .font(FontRegistry.azkar(size: 14, bold: isNext))
            Text(timeText)
                .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
        }
        .foregroundStyle(Color.white)
        .opacity(isNext ? 1 : 0.55)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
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
