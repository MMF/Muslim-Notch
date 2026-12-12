import SwiftUI

/// Fixed-size transparent canvas; the island is pinned to its top centre.
/// The black background is one `matchedGeometryEffect` group, so the notch-sized
/// idle shape, the reminder pill and the expanded panel morph into each other.
struct NotchRootView: View {
    let model: NotchViewModel
    @Namespace private var island

    var body: some View {
        let layout = model.layout
        ZStack(alignment: .top) {
            switch model.state {
            case .idle:
                islandShape(top: NotchLayout.ear, bottom: 8)
                    .frame(width: layout.idleSize.width, height: layout.idleSize.height)
                    // On a real notch the idle island is hidden by (and identical to) the hardware.
                    .opacity(layout.hasNotch ? 1 : 0)
                    .accessibilityHidden(true)

            case .reminder:
                Group {
                    switch model.compactContent {
                    case .azkar: CompactReminderView(model: model)
                    case .prayer(let event): CompactPrayerView(model: model, event: event)
                    }
                }
                    .frame(width: layout.compactSize.width, height: layout.compactSize.height)
                    .background(islandShape(top: NotchLayout.ear, bottom: 12))
                    .transition(.opacity)

            case .expanded:
                ExpandedPanelView(model: model)
                    .frame(width: layout.expandedSize.width, height: layout.expandedSize.height)
                    .background(
                        islandShape(top: NotchLayout.ear, bottom: 26)
                            .shadow(color: .black.opacity(0.35), radius: 12, y: 6)
                    )
                    .transition(model.reduceMotion
                                ? .opacity
                                : .opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
            }
        }
        .frame(width: layout.canvasSize.width, height: layout.canvasSize.height, alignment: .top)
        // The hosting view can briefly be taller than the canvas while the panel height
        // changes; keep the island pinned to the top.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // The island is always black to blend with the hardware, in light and dark mode.
        .environment(\.colorScheme, .dark)
    }

    private func islandShape(top: CGFloat, bottom: CGFloat) -> some View {
        NotchShape(topRadius: top, bottomRadius: bottom)
            .fill(Color.black)
            .matchedGeometryEffect(id: "island", in: island)
    }
}
