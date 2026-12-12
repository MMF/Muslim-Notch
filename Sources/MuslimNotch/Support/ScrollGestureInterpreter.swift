import AppKit

/// Turns raw scroll-wheel / trackpad events into discrete "next" / "previous" steps.
/// A trackpad swipe produces one step per gesture; a classic mouse wheel produces
/// one step per notch, rate-limited.
final class ScrollGestureInterpreter {
    enum Step { case next, previous }

    private var accumulated: CGFloat = 0
    private var firedThisGesture = false
    private var lastWheelStep = Date.distantPast
    private let threshold: CGFloat = 28

    func interpret(_ event: NSEvent) -> Step? {
        // Ignore inertial momentum after the fingers leave the trackpad.
        if !event.momentumPhase.isEmpty { return nil }

        // Deltas already describe how the *content* should move (the user's
        // natural-scrolling preference is applied by AppKit). Positive = forward:
        // content moving right (RTL page turn) or scrolling down advances.
        let dx = event.scrollingDeltaX, dy = event.scrollingDeltaY
        let delta = abs(dx) > abs(dy) ? dx : -dy

        if event.phase.isEmpty {
            // Mouse wheel: no gesture phases.
            guard abs(delta) > 0.5, Date().timeIntervalSince(lastWheelStep) > 0.25 else { return nil }
            lastWheelStep = Date()
            return delta > 0 ? .next : .previous
        }

        if event.phase.contains(.began) || event.phase.contains(.mayBegin) {
            accumulated = 0
            firedThisGesture = false
        }
        if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
            accumulated = 0
            firedThisGesture = false
            return nil
        }
        guard !firedThisGesture else { return nil }
        accumulated += delta
        if abs(accumulated) >= threshold {
            firedThisGesture = true
            return accumulated > 0 ? .next : .previous
        }
        return nil
    }
}
