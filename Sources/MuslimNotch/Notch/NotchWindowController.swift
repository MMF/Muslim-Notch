import AppKit
import SwiftUI

/// Owns the notch panel and drives the idle -> reminder -> expanded -> idle cycle.
///
/// Mouse strategy: the panel is ordered out while idle (zero cost, never blocks the
/// menu bar). While visible, the *window frame* is resized to the current state
/// (tight around the pill, or the full expanded panel) so it only ever swallows clicks
/// where the island actually is. The SwiftUI canvas inside never moves or resizes:
/// it is a fixed-size subview re-positioned so its top-centre stays glued to the notch,
/// which keeps the window resize invisible and the animations uninterrupted.
final class NotchWindowController {
    let model: NotchViewModel
    /// Called once a reminder is finished (closed after reading, or auto-dismissed).
    var onReminderFinished: (() -> Void)?

    private let panel = NotchPanel()
    private let container = NotchContainerView()
    private let hostingView: ClickThroughHostingView<NotchRootView>
    private var geometry: NotchGeometry?

    private var pointerInside = false
    private var autoDismissWork: DispatchWorkItem?
    private var autoDismissDeadline: Date?
    private var collapseWork: DispatchWorkItem?
    private var orderOutWork: DispatchWorkItem?
    private var menuWasTracking = false
    /// False while a panel opened from the menu has not been visited by the pointer yet.
    private var pointerHasEntered = false
    private var untouchedCloseWork: DispatchWorkItem?

    private var scrollMonitor: Any?
    private var keyMonitor: Any?
    private var outsideClickMonitor: Any?
    private let scrollInterpreter = ScrollGestureInterpreter()

    private var settings: AppSettings { model.settings }

    init(model: NotchViewModel) {
        self.model = model
        hostingView = ClickThroughHostingView(rootView: NotchRootView(model: model))
        // We position the hosting view by hand; it must never try to resize the window.
        hostingView.sizingOptions = []
        container.addSubview(hostingView)
        panel.contentView = container

        container.onMouseActivity = { [weak self] in self?.pointerMoved() }
        model.hover.onComplete = { [weak self] in self?.expand() }
        model.requestExpand = { [weak self] in self?.expand() }
        model.requestClose = { [weak self] in self?.close() }
        model.requestKeyboard = { [weak self] in self?.setKeyboard($0) }
        model.requestExtraHeight = { [weak self] in self?.setExtraHeight($0) }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.screensChanged() }
    }

    var isShowing: Bool { model.state != .idle }

    // MARK: - Showing

    func showReminder() { show(.azkar) }

    /// Shows the small pill announcing `content` (azkar reminder or a prayer alert).
    /// While the panel is expanded the user is busy reading, so nothing is shown.
    func show(_ content: CompactContent) {
        if model.state == .expanded { return }
        guard var geo = NotchGeometry.resolve(settings.display) else { return }
        orderOutWork?.cancel()

        let wasIdle = model.state == .idle
        if case .prayer = content { geo.layout.wing = NotchLayout.prayerWing } else { geo.layout.wing = NotchLayout.azkarWing }
        geometry = geo
        model.hover.delay = min(max(settings.hoverDelay, 1), 5)
        model.hover.reduceMotion = model.reduceMotion
        if wasIdle {
            model.layout = geo.layout
            model.compactContent = content
            pointerInside = false
        } else {
            // Already showing a pill: morph to the new content and width.
            withAnimation(model.morphAnimation) {
                model.layout = geo.layout
                model.compactContent = content
            }
        }
        setWindowFrame(geo.compactWindowFrame)
        panel.ignoresMouseEvents = false
        // orderFrontRegardless shows the panel without activating the app.
        panel.orderFrontRegardless()

        // Let the idle (notch-sized) island render first so the reminder grows out of it.
        DispatchQueue.main.async { [self] in
            withAnimation(model.morphAnimation) { model.state = .reminder }
            model.showToken += 1
        }
        scheduleAutoDismiss(after: settings.autoDismissSeconds)
    }

    private func expand() {
        guard model.state == .reminder, let geo = geometry else { return }
        cancelAutoDismiss()
        model.azkar.prepareForReminder(mode: settings.azkarOpenMode, fixedID: settings.fixedDhikrID)
        if case .prayer = model.compactContent {
            model.selectedTab = .prayer
        } else {
            model.selectedTab = settings.tabForNextOpen()
        }
        model.quran.loadIfNeeded()
        model.innerScrollActive = false
        pointerHasEntered = true

        // Grow the window first (invisible: canvas stays put), then morph the content.
        setWindowFrame(geo.expandedWindowFrame)
        withAnimation(model.morphAnimation) { model.state = .expanded }
        installMonitors()
        if settings.arrowKeysWhileHovering { setKeyboard(true) }
    }

    /// Opens the full panel directly on `tab` (menu bar "Show Prayer Times").
    /// Closes when the pointer leaves after visiting it, on a click elsewhere, or after
    /// a few seconds if the pointer never comes over.
    func showPanel(tab: PanelTab) {
        if model.state == .expanded {
            model.selectTab(tab)
            return
        }
        guard let geo = NotchGeometry.resolve(settings.display) else { return }
        orderOutWork?.cancel()
        cancelAutoDismiss()
        model.hover.cancel()
        if model.state == .idle { model.layout = geo.layout }
        geometry = geo
        if tab == .azkar {
            model.azkar.prepareForReminder(mode: settings.azkarOpenMode, fixedID: settings.fixedDhikrID)
        }
        model.quran.loadIfNeeded()
        model.selectedTab = tab
        model.innerScrollActive = false
        pointerHasEntered = geo.expandedRect.contains(NSEvent.mouseLocation)

        setWindowFrame(geo.expandedWindowFrame)
        panel.ignoresMouseEvents = false
        panel.orderFrontRegardless()
        DispatchQueue.main.async { [self] in
            withAnimation(model.morphAnimation) { model.state = .expanded }
        }
        installMonitors()

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.model.state == .expanded, !self.pointerHasEntered else { return }
            self.close()
        }
        untouchedCloseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: work)
    }

    /// Collapse back into the notch. The reminder then counts as done.
    func close() {
        guard model.state != .idle else { return }
        collapseWork?.cancel(); collapseWork = nil
        untouchedCloseWork?.cancel(); untouchedCloseWork = nil
        cancelAutoDismiss()
        removeMonitors()
        setKeyboard(false)
        model.hover.cancel()
        pointerInside = false

        withAnimation(model.collapseAnimation) { model.state = .idle }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.model.state == .idle else { return }
            self.panel.orderOut(nil)
            self.panel.ignoresMouseEvents = true
        }
        orderOutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (model.reduceMotion ? 0.3 : 0.6), execute: work)
        onReminderFinished?()
    }

    // MARK: - Window layout

    private func setWindowFrame(_ frame: CGRect) {
        guard let geo = geometry else { return }
        // Keep the canvas fixed in screen space: express its frame relative to the new window.
        let canvas = geo.canvasFrame
        hostingView.frame = CGRect(x: canvas.minX - frame.minX, y: canvas.minY - frame.minY,
                                   width: canvas.width, height: canvas.height)
        panel.setFrame(frame, display: true)
    }

    /// Grows or shrinks the expanded panel so a long ayah fits, capped at ~80% of the
    /// screen height (beyond that the ayah scrolls inside the panel). The window grows
    /// before the spring animation and shrinks after it, so nothing is ever clipped.
    private func setExtraHeight(_ requested: CGFloat) {
        guard var geo = geometry, model.state == .expanded else { return }
        let base = geo.layout.expandedSize.height - geo.layout.extraHeight
        let maxExtra = max(0, geo.screen.frame.height * 0.8 - base)
        let extra = min(max(0, requested), maxExtra)
        guard abs(extra - geo.layout.extraHeight) > 0.5 else { return }
        let growing = extra > geo.layout.extraHeight
        geo.layout.extraHeight = extra
        geometry = geo
        if growing { setWindowFrame(geo.expandedWindowFrame) }
        withAnimation(model.morphAnimation) { model.layout = geo.layout }
        if !growing {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self, let g = self.geometry, self.model.state == .expanded,
                      g.layout.extraHeight == extra else { return }
                self.setWindowFrame(g.expandedWindowFrame)
            }
        }
    }

    private func screensChanged() {
        guard model.state != .idle, let geo = NotchGeometry.resolve(settings.display) else { return }
        geometry = geo
        model.layout = geo.layout
        setWindowFrame(model.state == .expanded ? geo.expandedWindowFrame : geo.compactWindowFrame)
    }

    // MARK: - Pointer

    /// Called on every enter / move / exit reported by the tracking area. The position is
    /// read from NSEvent.mouseLocation and tested against the *visible* island rect, so
    /// the glow margin around the pill does not count as hovering, and spurious
    /// enter/exit pairs caused by window resizes are harmless.
    private func pointerMoved() {
        guard let geo = geometry else { return }
        let p = NSEvent.mouseLocation
        switch model.state {
        case .idle:
            break
        case .reminder:
            let inside = geo.compactRect.contains(p)
            guard inside != pointerInside else { return }
            pointerInside = inside
            if inside {
                pauseAutoDismiss()
                model.hover.begin()
            } else {
                model.hover.cancel()
                resumeAutoDismiss()
            }
        case .expanded:
            if geo.expandedRect.contains(p) {
                pointerHasEntered = true
                collapseWork?.cancel(); collapseWork = nil
            } else if pointerHasEntered {
                scheduleCollapse(after: 0.3)
            }
        }
    }

    /// Grace delay so a brief accidental exit does not close the panel.
    private func scheduleCollapse(after delay: TimeInterval) {
        guard collapseWork == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.collapseWork = nil
            guard self.model.state == .expanded, let geo = self.geometry else { return }
            // A pop-up menu (surah picker) runs its own event-tracking loop; pointer
            // positions over the menu are outside the panel but are not an exit.
            if RunLoop.main.currentMode == .eventTracking {
                self.menuWasTracking = true
                self.scheduleCollapse(after: 0.3)
                return
            }
            if self.menuWasTracking {
                self.menuWasTracking = false
                self.scheduleCollapse(after: 1.2)
                return
            }
            if geo.expandedRect.contains(NSEvent.mouseLocation) || !self.pointerHasEntered { return }
            self.close()
        }
        collapseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: - Auto-dismiss

    private func scheduleAutoDismiss(after seconds: TimeInterval) {
        autoDismissWork?.cancel()
        let seconds = max(seconds, 3)
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.model.state == .reminder, !self.pointerInside else { return }
            self.close()
        }
        autoDismissWork = work
        autoDismissDeadline = Date().addingTimeInterval(seconds)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func pauseAutoDismiss() {
        autoDismissWork?.cancel()
        autoDismissWork = nil
    }

    private func resumeAutoDismiss() {
        let remaining = autoDismissDeadline.map { $0.timeIntervalSinceNow } ?? settings.autoDismissSeconds
        scheduleAutoDismiss(after: max(remaining, 8))
    }

    private func cancelAutoDismiss() {
        autoDismissWork?.cancel()
        autoDismissWork = nil
        autoDismissDeadline = nil
    }

    // MARK: - Scroll & keyboard

    private func installMonitors() {
        removeMonitors()
        // Local monitors see events delivered to this app. Scroll events go to the
        // window under the pointer even when the app is inactive, so this works without
        // ever taking focus.
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, event.window === self.panel, self.model.state == .expanded else { return event }
            let vertical = abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX)
            if self.model.innerScrollActive && vertical { return event }
            if let step = self.scrollInterpreter.interpret(event) {
                self.model.step(step == .next ? 1 : -1)
            }
            return nil
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.panel, self.model.state == .expanded else { return event }
            if event.keyCode == 53 { self.close(); return nil }                    // Esc
            if self.panel.firstResponder is NSTextView { return event }              // typing in a field
            switch event.keyCode {
            case 123, 125: self.model.step(1); return nil    // ← / ↓ : next (RTL reading order)
            case 124, 126: self.model.step(-1); return nil   // → / ↑ : previous
            default: return event
            }
        }
        // A *global* monitor sees clicks delivered to other apps, i.e. clicks outside
        // the panel: treat them as "done". Mouse-button monitors need no permission.
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, self.model.state == .expanded, let geo = self.geometry,
                  !geo.expandedRect.contains(NSEvent.mouseLocation) else { return }
            self.close()
        }
    }

    private func removeMonitors() {
        if let m = scrollMonitor { NSEvent.removeMonitor(m) }
        if let m = keyMonitor { NSEvent.removeMonitor(m) }
        if let m = outsideClickMonitor { NSEvent.removeMonitor(m) }
        scrollMonitor = nil
        keyMonitor = nil
        outsideClickMonitor = nil
    }

    /// Lets the panel become key without activating the app (the frontmost app stays
    /// frontmost). Used only on explicit user action; handed back on close.
    private func setKeyboard(_ on: Bool) {
        if on {
            guard model.state == .expanded else { return }
            panel.allowsKey = true
            panel.makeKey()
        } else {
            if panel.isKeyWindow {
                panel.makeFirstResponder(nil)
                panel.resignKey()
            }
            panel.allowsKey = false
        }
        model.keyboardActive = on
    }
}
