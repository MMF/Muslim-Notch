import AppKit
import Observation
import ServiceManagement
import SwiftUI

/// Wires the stores, scheduler and notch overlay together. One instance for the app's lifetime.
@Observable
final class AppEnvironment {
    let settings = AppSettings()
    let azkar = AzkarStore()
    let quran = QuranStore()
    let prayer: PrayerStore
    let scheduler: ReminderScheduler
    @ObservationIgnored let prayerScheduler: PrayerScheduler
    let notchModel: NotchViewModel
    @ObservationIgnored private(set) var notch: NotchWindowController?
    /// SwiftUI's `openSettings` action, captured from the menu bar scene.
    @ObservationIgnored var openSettingsAction: OpenSettingsAction?
    @ObservationIgnored private var fallbackSettingsWindow: NSWindow?
    @ObservationIgnored private let widgets = WidgetRefresher()

    init() {
        scheduler = ReminderScheduler(settings: settings)
        prayer = PrayerStore(settings: settings)
        prayerScheduler = PrayerScheduler(store: prayer)
        notchModel = NotchViewModel(settings: settings, azkar: azkar, quran: quran, prayer: prayer)
    }

    func start() {
        FontRegistry.registerBundledFonts()
        let controller = NotchWindowController(model: notchModel)
        notch = controller
        notchModel.openSettings = { [weak self] in
            self?.notch?.close()
            self?.openSettings()
        }
        scheduler.onFire = { [weak self] in self?.fireReminder(manual: false) }
        scheduler.start()
        prayerScheduler.onEvent = { [weak self] in self?.firePrayerAlert($0, manual: false) }
        prayerScheduler.start()
        if settings.respectFocus { SystemConditions.requestFocusAuthorizationIfNeeded() }
        widgets.start()
    }

    /// Clicking a widget opens `muslimnotch://prayer` or `muslimnotch://azkar`.
    func handle(url: URL) {
        guard url.scheme == "muslimnotch" else { return }
        switch url.host {
        case "prayer": notch?.showPanel(tab: .prayer)
        case "azkar": notch?.showPanel(tab: .azkar)
        default: break
        }
    }

    /// `manual` = the user asked for it from the menu: skip all the "stay quiet" checks.
    func fireReminder(manual: Bool) {
        guard let notch else { return }
        if !manual {
            if settings.isPaused || notch.isShowing { return }
            if settings.skipWhenFullScreen,
               let screen = NotchGeometry.pickScreen(settings.display),
               SystemConditions.isFullScreenAppActive(on: screen) { return }
            if settings.respectFocus, SystemConditions.isFocusActive() { return }
        }
        notch.showReminder()
        if settings.soundEnabled { SoundPlayer.play(settings.soundName) }
    }

    // MARK: Prayer

    /// Shows a prayer alert pill (15 minutes before, or at the adhan). Prayer alerts are
    /// not affected by "Pause reminders", but do respect the full-screen and Focus options.
    func firePrayerAlert(_ event: PrayerEvent, manual: Bool) {
        guard let notch else { return }
        if !manual {
            if settings.skipWhenFullScreen,
               let screen = NotchGeometry.pickScreen(settings.display),
               SystemConditions.isFullScreenAppActive(on: screen) { return }
            if settings.respectFocus, SystemConditions.isFocusActive() { return }
        }
        notch.show(.prayer(event))
        if settings.prayerSoundEnabled { SoundPlayer.play(settings.soundName) }
    }

    /// Menu bar "Show Prayer Times": opens the panel directly on the prayer tab.
    func showPrayerTimes() {
        notch?.showPanel(tab: .prayer)
    }

    /// Testing aid: an early-warning pill for the next prayer.
    func previewPrayerAlert() {
        guard let next = prayer.next(after: Date()) else { return showPrayerTimes() }
        firePrayerAlert(PrayerEvent(kind: .before, prayer: next, fireDate: Date()), manual: true)
    }

    // MARK: Pause

    func pause(for interval: TimeInterval) {
        settings.pausedUntil = Date().addingTimeInterval(interval)
    }

    func pauseUntilTomorrow() {
        let cal = Calendar.current
        settings.pausedUntil = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date()))
    }

    func resume() { settings.pausedUntil = nil }

    // MARK: Settings window

    func openSettings() {
        // A menu bar app must activate itself or the Settings window opens behind others.
        NSApp.activate()
        if let openSettingsAction {
            openSettingsAction()
        } else {
            showFallbackSettingsWindow()
        }
    }

    private func showFallbackSettingsWindow() {
        if fallbackSettingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(env: self)))
            window.title = "Muslim Notch Settings"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            fallbackSettingsWindow = window
        }
        fallbackSettingsWindow?.makeKeyAndOrderFront(nil)
    }

    // MARK: Launch at login

    var launchAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    func setLaunchAtLogin(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}
