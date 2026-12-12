import AppKit

/// Where the notch (or the fallback pill) lives on a given screen, and the sizes of
/// every overlay state. Pure geometry, no AppKit state.
struct NotchLayout: Equatable {
    /// Width of the outward "ears" drawn on each side of the island's top edge.
    static let ear: CGFloat = 6
    /// How far the reminder widens beyond the notch on each side.
    static let azkarWing: CGFloat = 56    // icons only, no text: a tighter pill
    static let prayerWing: CGFloat = 104  // icon + Arabic prayer name / countdown
    static let expandedBody = CGSize(width: 480, height: 250)
    /// Extra room around the visible shape so glows and shadows are not clipped.
    static let shadowMargin = CGSize(width: 18, height: 22)

    var hasNotch: Bool
    /// Physical notch size (for screens without a notch: a narrow virtual gap
    /// with the height of the menu bar).
    var notchSize: CGSize
    /// Width of each wing of the reminder pill (depends on what it shows).
    var wing: CGFloat = NotchLayout.azkarWing
    /// Added to the expanded panel's minimum height so a long ayah fits.
    var extraHeight: CGFloat = 0

    var idleSize: CGSize { CGSize(width: notchSize.width + 2 * Self.ear, height: notchSize.height) }
    var compactSize: CGSize { CGSize(width: notchSize.width + 2 * wing + 2 * Self.ear, height: notchSize.height) }
    var expandedSize: CGSize {
        CGSize(width: max(Self.expandedBody.width, notchSize.width + 140) + 2 * Self.ear,
               height: notchSize.height + Self.expandedBody.height + extraHeight)
    }
    /// Fixed-size SwiftUI canvas: big enough for the largest state plus shadow room.
    var canvasSize: CGSize {
        CGSize(width: expandedSize.width + 2 * Self.shadowMargin.width,
               height: expandedSize.height + Self.shadowMargin.height)
    }
}

struct NotchGeometry {
    let screen: NSScreen
    var layout: NotchLayout
    /// Horizontal centre of the notch and top edge of the screen, in global screen coordinates.
    let midX: CGFloat
    let top: CGFloat

    static func resolve(_ choice: DisplayChoice) -> NotchGeometry? {
        guard let screen = pickScreen(choice) else { return nil }
        return NotchGeometry(screen: screen)
    }

    static func pickScreen(_ choice: DisplayChoice) -> NSScreen? {
        let screens = NSScreen.screens
        switch choice {
        case .automatic:
            return screens.first(where: { $0.hasNotch }) ?? NSScreen.main ?? screens.first
        case .main:
            return NSScreen.main ?? screens.first
        case .specific(let id):
            return screens.first(where: { $0.displayID == id })
                ?? screens.first(where: { $0.hasNotch }) ?? NSScreen.main ?? screens.first
        }
    }

    init(screen: NSScreen) {
        self.screen = screen
        let frame = screen.frame
        top = frame.maxY
        if screen.hasNotch,
           let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            // The notch is the gap between the two usable top areas. The auxiliary
            // rects are in global screen coordinates.
            let notchMinX = left.maxX
            let notchWidth = right.minX - left.maxX
            midX = notchMinX + notchWidth / 2
            layout = NotchLayout(hasNotch: true,
                                 notchSize: CGSize(width: notchWidth, height: screen.safeAreaInsets.top))
        } else {
            let menuBar = frame.maxY - screen.visibleFrame.maxY
            let height = menuBar > 0 ? menuBar : max(NSStatusBar.system.thickness, 24)
            midX = frame.midX
            layout = NotchLayout(hasNotch: false, notchSize: CGSize(width: 28, height: height))
        }
    }

    // MARK: Rects in global screen coordinates (origin bottom-left)

    private func topCentered(_ size: CGSize) -> CGRect {
        CGRect(x: midX - size.width / 2, y: top - size.height, width: size.width, height: size.height)
    }

    var canvasFrame: CGRect { topCentered(layout.canvasSize) }
    var compactRect: CGRect { topCentered(layout.compactSize) }
    var expandedRect: CGRect { topCentered(layout.expandedSize) }

    /// Window frame while the small reminder shows: the pill plus a little glow room.
    /// Kept tight so the panel never covers menu-bar items it does not need.
    var compactWindowFrame: CGRect {
        let m = NotchLayout.shadowMargin
        let r = compactRect
        return CGRect(x: r.minX - m.width, y: r.minY - m.height, width: r.width + 2 * m.width, height: r.height + m.height)
    }

    var expandedWindowFrame: CGRect { canvasFrame }
}

extension NSScreen {
    var hasNotch: Bool { safeAreaInsets.top > 0 && auxiliaryTopLeftArea != nil }
}
