import AppKit
import Foundation
import WidgetKit

/// Keeps the desktop widgets (MuslimNotchWidgets.appex) in step with the app. The
/// widgets read the app's preferences themselves, so they only need a nudge when those
/// change (location, method, azkar list, tasbeeh counts) or the clock or time zone jumps.
final class WidgetRefresher {
    private var observers: [NSObjectProtocol] = []
    private var pending: DispatchWorkItem?

    func start() {
        let center = NotificationCenter.default
        for name in [UserDefaults.didChangeNotification, .NSSystemTimeZoneDidChange, .NSSystemClockDidChange] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.scheduleReload()
            })
        }
        // Waking from sleep can skip timeline refreshes.
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                self?.scheduleReload()
            })
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Coalesces bursts (a tasbeeh run, dragging a stepper) into one reload.
    private func scheduleReload() {
        pending?.cancel()
        let work = DispatchWorkItem { WidgetCenter.shared.reloadAllTimelines() }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }
}
