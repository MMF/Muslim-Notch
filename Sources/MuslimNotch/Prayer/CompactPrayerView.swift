import SwiftUI

/// The prayer alert pill, in Arabic. Right wing: the prayer's icon and name.
/// Left wing: a live countdown ("بعد ١٤:٥٩") before the adhan, or "حان الآن" at the adhan.
struct CompactPrayerView: View {
    let model: NotchViewModel
    let event: PrayerEvent
    @State private var appeared = false
    @State private var glow = 0.0
    @State private var bounce = 0

    var body: some View {
        let layout = model.layout
        let wing = layout.wing
        let still = model.reduceMotion
        let isAdhan = event.kind == .adhan

        HStack(spacing: 0) {
            // Left wing (read last in RTL): what is happening.
            Group {
                if isAdhan {
                    Text("حان الآن")
                        .font(FontRegistry.azkar(size: 14, bold: true))
                        .foregroundStyle(Theme.gold)
                } else {
                    // Ticks once a second, only while the pill is on screen.
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        Text("بعد " + PrayerStore.countdown(event.prayer.date.timeIntervalSince(ctx.date)))
                            .font(FontRegistry.azkar(size: 14, bold: true))
                            .monospacedDigit()
                            .foregroundStyle(Theme.text)
                            .contentTransition(.numericText(countsDown: true))
                    }
                }
            }
            .environment(\.layoutDirection, .rightToLeft)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: wing)
            .offset(x: appeared || still ? 0 : 20)
            .opacity(appeared ? 1 : 0)

            Color.clear.frame(width: layout.notchSize.width)

            // Right wing: icon + "صلاة العصر".
            HStack(spacing: 5) {
                Text("صلاة " + event.prayer.arabicName)
                    .font(FontRegistry.azkar(size: 14, bold: true))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                ZStack {
                    HoverRing(progress: model.hover.progress)
                    Image(systemName: event.prayer.prayer.symbol)
                        .font(.system(size: 12, weight: .semibold))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(event.prayer.prayer.color)
                        .symbolEffect(.bounce, value: bounce)
                }
                .frame(width: 24)
            }
            .frame(width: wing)
            .scaleEffect(appeared || still ? 1 : 0.4, anchor: .leading)
            .offset(x: appeared || still ? 0 : -20)
            .opacity(appeared ? 1 : 0)
        }
        .padding(.horizontal, NotchLayout.ear)
        .frame(maxHeight: .infinity)
        .background(alignment: .bottom) {
            GeometryReader { geo in
                Capsule()
                    .fill(Theme.mint.opacity(0.85))
                    .frame(width: max(0, (geo.size.width - 40) * model.hover.progress), height: 2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 1)
                    .opacity(model.hover.progress > 0 ? 1 : 0)
            }
        }
        .shadow(color: (isAdhan ? Theme.gold : Theme.mint).opacity(0.6 * glow), radius: 10)
        .onAppear(perform: entrance)
        .onChange(of: model.showToken) {
            appeared = false
            DispatchQueue.main.async(execute: entrance)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isAdhan
            ? "It is time for \(event.prayer.prayer.englishName) prayer"
            : "\(event.prayer.prayer.englishName) prayer in \(Int(event.prayer.date.timeIntervalSinceNow / 60) + 1) minutes")
        .accessibilityHint("Hover, or activate, to open prayer times.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.requestExpand() }
    }

    private func entrance() {
        guard !model.reduceMotion else {
            withAnimation(.easeInOut(duration: 0.25)) { appeared = true }
            return
        }
        withAnimation(.spring(response: 0.55, dampingFraction: 0.65).delay(0.12)) { appeared = true }
        bounce += 1
        // The adhan alert glows twice, the early warning once.
        let pulses = event.kind == .adhan ? 2 : 1
        for i in 0..<pulses {
            let start = 0.1 + Double(i) * 1.3
            DispatchQueue.main.asyncAfter(deadline: .now() + start) {
                withAnimation(.easeOut(duration: 0.5)) { glow = 1 }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + start + 0.6) {
                withAnimation(.easeInOut(duration: 0.7)) { glow = 0 }
            }
        }
    }
}
