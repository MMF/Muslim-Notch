import AppKit
import SwiftUI
import Observation

enum NotchState: Equatable {
    case idle, reminder, expanded
}

/// What the small pill is announcing.
enum CompactContent: Equatable {
    case azkar
    case prayer(PrayerEvent)
}

/// UI state of the overlay, shared by the window controller (AppKit) and the SwiftUI views.
@Observable
final class NotchViewModel {
    var state: NotchState = .idle
    var layout = NotchLayout(hasNotch: true, notchSize: CGSize(width: 185, height: 32))
    var selectedTab: PanelTab = .azkar
    var compactContent: CompactContent = .azkar
    /// Bumped each time a reminder appears; the compact view pulses once per value.
    var showToken = 0
    /// Direction of the last next/previous step, for slide transitions (+1 next, -1 previous).
    var stepDirection = 1
    /// Set by the Quran tab while a long ayah is inside its own ScrollView, so vertical
    /// scrolling scrolls the text instead of turning the page.
    var innerScrollActive = false
    /// True while the panel accepts keyboard input (jump-to-ayah field, opt-in arrow keys).
    var keyboardActive = false
    /// Bumped on every counted tasbeeh tap (drives the press animation).
    var tasbeehTapToken = 0
    /// Bumped when a tasbeeh target is reached (drives the celebration).
    var celebrationToken = 0

    let hover = HoverIntentTracker()
    let settings: AppSettings
    let azkar: AzkarStore
    let quran: QuranStore
    let prayer: PrayerStore

    // Callbacks into the window controller / app.
    @ObservationIgnored var requestExpand: () -> Void = {}
    @ObservationIgnored var requestClose: () -> Void = {}
    @ObservationIgnored var requestKeyboard: (Bool) -> Void = { _ in }
    @ObservationIgnored var openSettings: () -> Void = {}
    /// Asks the window controller for this much extra panel height (Quran tab).
    @ObservationIgnored var requestExtraHeight: (CGFloat) -> Void = { _ in }

    init(settings: AppSettings, azkar: AzkarStore, quran: QuranStore, prayer: PrayerStore) {
        self.settings = settings
        self.azkar = azkar
        self.quran = quran
        self.prayer = prayer
    }

    var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Springs everywhere; a plain short fade when Reduce Motion is on.
    var morphAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.42, dampingFraction: 0.8)
    }
    var collapseAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.36, dampingFraction: 0.9)
    }
    var pageAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.35, dampingFraction: 0.86)
    }

    /// Next (+1) / previous (-1) on whichever tab is showing.
    func step(_ delta: Int) {
        stepDirection = delta
        withAnimation(pageAnimation) {
            switch selectedTab {
            case .azkar: azkar.step(delta)
            case .quran: delta > 0 ? quran.next() : quran.previous()
            case .prayer: break
            }
        }
    }

    /// Tasbeeh: a click anywhere on the panel counts the dhikr being shown
    /// (controls inside the panel still handle their own clicks first).
    func countCurrentDhikr() {
        guard state == .expanded, selectedTab == .azkar, settings.tasbeehEnabled,
              let dhikr = azkar.current else { return }
        var reached = false
        withAnimation(pageAnimation) { reached = azkar.increment(dhikr) }
        // Felt only on Force Touch trackpads, and only while a finger is on the pad.
        NSHapticFeedbackManager.defaultPerformer.perform(reached ? .levelChange : .generic, performanceTime: .now)
        tasbeehTapToken += 1
        if reached { celebrationToken += 1 }
    }

    func selectTab(_ tab: PanelTab) {
        guard tab != selectedTab else { return }
        let order: [PanelTab] = [.azkar, .quran, .prayer]
        stepDirection = (order.firstIndex(of: tab) ?? 0) > (order.firstIndex(of: selectedTab) ?? 0) ? 1 : -1
        withAnimation(pageAnimation) { selectedTab = tab }
        if tab != .quran { requestExtraHeight(0) }
        if tab == .quran { quran.loadIfNeeded() }
    }
}
