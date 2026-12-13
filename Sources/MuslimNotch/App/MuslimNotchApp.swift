import AppKit
import SwiftUI

@main
struct MuslimNotchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(env: delegate.env)
        } label: {
            Image(systemName: delegate.env.settings.isPaused ? "moon.zzz" : "moon.stars")
                .accessibilityLabel("Muslim Notch")
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView(env: delegate.env)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let env: AppEnvironment = {
        // Must run before the stores read UserDefaults.
        LegacyDefaultsMigration.run()
        return AppEnvironment()
    }()

    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach(env.handle(url:))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // LSUIElement in Info.plist already hides the Dock icon; this also covers
        // running the bare binary (swift run) during development.
        NSApp.setActivationPolicy(.accessory)
        env.start()
        #if DEBUG
        DebugSnapshots.runIfRequested(env: env)
        DebugDemo.runIfRequested(env: env)
        #endif
        // Testing aid: `open "Muslim Notch.app" --args --show-now` shows a reminder at launch.
        if CommandLine.arguments.contains("--show-now") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [env] in env.fireReminder(manual: true) }
        }
        // `--show-prayer-alert` previews the "prayer in N minutes" pill.
        if CommandLine.arguments.contains("--show-prayer-alert") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [env] in env.previewPrayerAlert() }
        }
    }
}

private struct MenuContent: View {
    let env: AppEnvironment
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        // Hand SwiftUI's openSettings action to the app so the notch panel's gear can use it.
        let _ = capture()
        let settings = env.settings

        if let next = env.scheduler.nextFireDate, !settings.isPaused {
            Text("Next reminder: \(next.formatted(date: isToday(next) ? .omitted : .abbreviated, time: .shortened))")
        } else if let until = settings.pausedUntil, settings.isPaused {
            Text("Paused until \(until.formatted(date: isToday(until) ? .omitted : .abbreviated, time: .shortened))")
        } else {
            Text("No reminders scheduled")
        }

        Button("Show Reminder Now") { env.fireReminder(manual: true) }
            .keyboardShortcut("r")
        Button("Show Prayer Times") { env.showPrayerTimes() }
            .keyboardShortcut("p")

        if let next = env.prayer.next(after: Date()) {
            Text("Next prayer: \(next.prayer.englishName) \(next.date.formatted(date: .omitted, time: .shortened)) — \(next.arabicName) \(env.prayer.timeString(next.date))")
        } else if !env.prayer.hasLocation {
            Text("Prayer times: set your location in Settings")
        }

        Divider()

        if settings.isPaused {
            Button("Resume Reminders") { env.resume() }
        } else {
            Menu("Pause") {
                Button("For 1 Hour") { env.pause(for: 3600) }
                Button("Until Tomorrow") { env.pauseUntilTomorrow() }
            }
        }

        Divider()

        Button("Settings…") {
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",")

        Button("Quit Muslim Notch") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func capture() {
        if env.openSettingsAction == nil { env.openSettingsAction = openSettings }
    }

    private func isToday(_ date: Date) -> Bool { Calendar.current.isDateInToday(date) }
}
