import SwiftUI

/// The dropped-down panel: a top strip level with the notch (tabs on the left wing,
/// controls on the right wing), then the selected tab.
struct ExpandedPanelView: View {
    let model: NotchViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                TabSwitcher(model: model)
                Spacer(minLength: model.layout.notchSize.width + 8)
                HStack(spacing: 12) {
                    IconButton(symbol: "gearshape", label: "Settings") { model.openSettings() }
                    IconButton(symbol: "xmark", label: "Close") { model.requestClose() }
                }
            }
            .padding(.horizontal, NotchLayout.ear + 16)
            .frame(height: max(model.layout.notchSize.height, 28))

            ZStack {
                switch model.selectedTab {
                case .azkar:
                    AzkarTabView(model: model).transition(PageTransition.make(model))
                case .quran:
                    QuranTabView(model: model).transition(PageTransition.make(model))
                case .prayer:
                    PrayerTabView(model: model).transition(PageTransition.make(model))
                }
            }
            .padding(.horizontal, NotchLayout.ear + 16)
            .padding(.top, 4)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .foregroundStyle(Theme.text)
        // Tasbeeh: clicking anywhere on the black panel counts (Azkar tab only).
        // Buttons, dots and menus inside take precedence over this parent gesture.
        .contentShape(Rectangle())
        .onTapGesture { model.countCurrentDhikr() }
    }
}

enum PageTransition {
    /// Short slide + fade in reading direction (RTL: "next" enters from the left).
    /// A plain crossfade under Reduce Motion.
    static func make(_ model: NotchViewModel) -> AnyTransition {
        guard !model.reduceMotion else { return .opacity }
        let d: CGFloat = model.stepDirection > 0 ? 1 : -1
        return .asymmetric(
            insertion: .offset(x: -36 * d).combined(with: .opacity),
            removal: .offset(x: 36 * d).combined(with: .opacity))
    }
}

private struct TabSwitcher: View {
    let model: NotchViewModel

    var body: some View {
        // Laid out left-to-right, so the first tab in reading order (Azkar) is rightmost.
        HStack(spacing: 1) {
            tab(.prayer, "صلاة", "Prayer times")
            tab(.quran, "قرآن", "Quran")
            tab(.azkar, "أذكار", "Azkar")
        }
        .padding(2)
        .background(Capsule().fill(Theme.faint))
    }

    private func tab(_ tab: PanelTab, _ title: String, _ a11y: String) -> some View {
        let selected = model.selectedTab == tab
        return Button { model.selectTab(tab) } label: {
            Text(title)
                .font(FontRegistry.azkar(size: 13, bold: true))
                .padding(.horizontal, 8)
                .padding(.vertical, 1)
                .foregroundStyle(selected ? Color.black : Theme.text)
                .background(Capsule().fill(selected ? Theme.gold : .clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(a11y)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct IconButton: View {
    let symbol: String
    let label: String
    var size: CGFloat = 11
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .frame(width: 22, height: 22)
                .foregroundStyle(hovering ? Theme.text : Theme.secondary)
                .background(Circle().fill(hovering ? Theme.faint : .clear))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

/// next/previous controls laid out for RTL reading: "next" on the left.
struct PagerControls<Center: View>: View {
    let model: NotchViewModel
    @ViewBuilder var center: Center

    var body: some View {
        HStack {
            IconButton(symbol: "chevron.left", label: "Next", size: 12) { model.step(1) }
            Spacer()
            center
            Spacer()
            IconButton(symbol: "chevron.right", label: "Previous", size: 12) { model.step(-1) }
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}
