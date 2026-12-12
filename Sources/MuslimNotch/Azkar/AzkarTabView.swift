import AppKit
import SwiftUI

struct AzkarTabView: View {
    let model: NotchViewModel
    @State private var pressed = false

    private var store: AzkarStore { model.azkar }
    private var settings: AppSettings { model.settings }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                if let dhikr = store.current {
                    dhikrText(dhikr)
                        .id(dhikr.id)
                        .transition(PageTransition.make(model))
                } else {
                    Text("Add azkar in Settings")
                        .foregroundStyle(Theme.secondary)
                }
                CelebrationView(trigger: model.celebrationToken)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if settings.tasbeehEnabled, let dhikr = store.current {
                counterRow(dhikr)
            }

            PagerControls(model: model) { dots }
        }
        .onChange(of: model.tasbeehTapToken) { pressAnimation() }
    }

    private func dhikrText(_ dhikr: Dhikr) -> some View {
        Text(dhikr.text)
            .font(FontRegistry.azkar(size: 34, bold: true))
            .multilineTextAlignment(.center)
            .lineSpacing(6)
            .lineLimit(4)
            .minimumScaleFactor(0.5)
            .environment(\.layoutDirection, .rightToLeft)
            .padding(.horizontal, 8)
            .scaleEffect(pressed ? 0.94 : 1)
            .accessibilityLabel(dhikr.text)
            .accessibilityHint(settings.tasbeehEnabled ? "Activate to count" : "")
            .accessibilityAddTraits(settings.tasbeehEnabled ? .isButton : [])
            .accessibilityAction { model.countCurrentDhikr() }
    }

    private func counterRow(_ dhikr: Dhikr) -> some View {
        let count = store.count(for: dhikr)
        let target = dhikr.target
        let done = target.map { count >= $0 } ?? false
        return HStack(spacing: 8) {
            if let target {
                // Fills right-to-left, matching the Arabic reading direction.
                Capsule().fill(Theme.faint)
                    .frame(width: 90, height: 4)
                    .overlay(alignment: .trailing) {
                        Capsule().fill(done ? Theme.gold : Theme.mint)
                            .frame(width: 90 * CGFloat(min(count, target)) / CGFloat(max(target, 1)), height: 4)
                    }
            }
            Text(target.map { "\(ArabicNumerals.string(count)) / \(ArabicNumerals.string($0))" } ?? ArabicNumerals.string(count))
                .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(done ? Theme.gold : Theme.secondary)
                .contentTransition(.numericText())
            if done {
                Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.gold)
                    .transition(.scale.combined(with: .opacity))
            }
            if count > 0 {
                IconButton(symbol: "arrow.counterclockwise", label: "Reset counter", size: 9) {
                    withAnimation(model.pageAnimation) { store.resetCount(dhikr) }
                }
            }
        }
        .frame(height: 22)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(target.map { "Count \(count) of \($0)" } ?? "Count \(count)")
    }

    @ViewBuilder private var dots: some View {
        let n = store.azkar.count
        if n > 9 {
            Text("\(ArabicNumerals.string(store.currentIndex + 1)) / \(ArabicNumerals.string(n))")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.secondary)
        } else if n > 1 {
            HStack(spacing: 6) {
                // Dots run right-to-left so the first dhikr is the rightmost dot.
                ForEach((0..<n).reversed(), id: \.self) { i in
                    Circle()
                        .fill(i == store.currentIndex ? Theme.gold : Theme.faint.opacity(2.5))
                        .frame(width: 6, height: 6)
                        .contentShape(Rectangle().inset(by: -4))
                        .onTapGesture {
                            let delta = i - store.currentIndex
                            guard delta != 0 else { return }
                            model.stepDirection = delta > 0 ? 1 : -1
                            withAnimation(model.pageAnimation) { store.currentIndex = i }
                        }
                        .accessibilityLabel("Dhikr \(i + 1) of \(n)")
                        .accessibilityAddTraits(i == store.currentIndex ? .isSelected : [])
                }
            }
        }
    }

    /// Soft "press" on the dhikr text for each counted tap.
    private func pressAnimation() {
        guard !model.reduceMotion else { return }
        withAnimation(.spring(response: 0.15, dampingFraction: 0.6)) { pressed = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { pressed = false }
        }
    }
}

/// A small burst of sparkles when a tasbeeh target is reached.
private struct CelebrationView: View {
    let trigger: Int
    @State private var burst = false
    @State private var visible = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ForEach(0..<12, id: \.self) { i in
                let angle = Double(i) / 12 * 2 * .pi
                Image(systemName: i.isMultiple(of: 3) ? "star.fill" : "sparkle")
                    .font(.system(size: i.isMultiple(of: 2) ? 9 : 12))
                    .foregroundStyle(i.isMultiple(of: 2) ? Theme.gold : Theme.mint)
                    .offset(x: burst ? cos(angle) * 120 : 0, y: burst ? sin(angle) * 70 : 0)
                    .scaleEffect(burst ? 1 : 0.2)
            }
        }
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) {
            if reduceMotion {
                withAnimation(.easeInOut(duration: 0.2)) { visible = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                    withAnimation(.easeInOut(duration: 0.3)) { visible = false }
                }
                return
            }
            visible = true
            withAnimation(.spring(response: 0.7, dampingFraction: 0.7)) { burst = true }
            withAnimation(.easeOut(duration: 0.5).delay(0.6)) { visible = false }
            // Reset while invisible so the next target starts from the centre again.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { burst = false }
        }
    }
}
