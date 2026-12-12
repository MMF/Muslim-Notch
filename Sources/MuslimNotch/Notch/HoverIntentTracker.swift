import SwiftUI
import Observation

/// "Did the user really mean to hover?" Starts a countdown when the pointer enters
/// the reminder; fires `onComplete` only if it stays for `delay` continuous seconds.
/// The visible progress is a single SwiftUI animation from 0 to 1, so nothing ticks
/// on a timer while it fills.
@Observable
final class HoverIntentTracker {
    private(set) var progress: Double = 0
    private(set) var isTracking = false
    var delay: TimeInterval = 2
    var reduceMotion = false
    @ObservationIgnored var onComplete: (() -> Void)?
    @ObservationIgnored private var work: DispatchWorkItem?

    func begin() {
        guard !isTracking else { return }
        isTracking = true
        withAnimation(.linear(duration: delay)) { progress = 1 }
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.isTracking else { return }
            self.isTracking = false
            self.onComplete?()
            self.progress = 0
        }
        work = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    func cancel() {
        work?.cancel()
        work = nil
        guard isTracking || progress > 0 else { return }
        isTracking = false
        withAnimation(.easeOut(duration: reduceMotion ? 0.1 : 0.25)) { progress = 0 }
    }
}
