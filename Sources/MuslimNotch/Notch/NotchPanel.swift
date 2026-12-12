import AppKit
import SwiftUI

/// Borderless, transparent, non-activating panel that sits over the notch.
/// `.nonactivatingPanel` means clicks never activate this app, so the app the user is
/// working in keeps focus and stays frontmost.
final class NotchPanel: NSPanel {
    /// Normally false: the panel never takes keyboard focus. Temporarily true only when
    /// the user clicks the jump-to-ayah field or opts into arrow-key navigation.
    var allowsKey = false

    init() {
        super.init(contentRect: .zero,
                   styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                   backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isFloatingPanel = true
        // Above the menu bar (.mainMenu = 24) so the island can cover the notch strip.
        level = .statusBar
        // Every Space, unaffected by Exposé/Mission Control, visible over full-screen
        // apps, and skipped by Cmd-` window cycling.
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        hidesOnDeactivate = false      // the app is never active; don't vanish
        isMovable = false
        isReleasedWhenClosed = false
        isExcludedFromWindowsMenu = true
        animationBehavior = .none      // SwiftUI does all the animating
        becomesKeyOnlyIfNeeded = true
        ignoresMouseEvents = true
    }

    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }
}

/// Hosting view that reacts to the first click even though its window is never key/active.
final class ClickThroughHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Root view of the panel. Owns the tracking area. `.activeAlways` is the key option:
/// the default tracking modes only report while the app is active, and this app never is.
final class NotchContainerView: NSView {
    var onMouseActivity: (() -> Void)?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero,
            options: [.activeAlways, .mouseEnteredAndExited, .mouseMoved, .inVisibleRect],
            owner: self, userInfo: nil))
    }

    override func mouseEntered(with event: NSEvent) { onMouseActivity?() }
    override func mouseMoved(with event: NSEvent) { onMouseActivity?() }
    override func mouseExited(with event: NSEvent) { onMouseActivity?() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
