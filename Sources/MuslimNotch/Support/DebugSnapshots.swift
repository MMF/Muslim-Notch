import AppKit
import SwiftUI

extension DebugSnapshots {
    /// Debug snapshots render the prayer tab at a fixed time of day; nil in release builds.
    static var nowOverride: Date? {
        #if DEBUG
        fixedNow
        #else
        nil
        #endif
    }

    /// Always false in release builds.
    static var isRenderingSnapshot: Bool {
        #if DEBUG
        isRendering
        #else
        false
        #endif
    }
}

#if !DEBUG
enum DebugSnapshots {}
#endif

#if DEBUG

/// Debug-only: `MuslimNotch --render-snapshots <dir>` renders every overlay state to PNG
/// (no Screen Recording permission needed), then quits. Used to check layout and fonts,
/// and to produce the README screenshots. Settings it touches are restored afterwards.
enum DebugSnapshots {
    /// AppKit-backed controls (pop-up menus) cannot be drawn by ImageRenderer; views
    /// show a plain stand-in while this is true.
    static var isRendering = false
    private static var hostWindow: NSWindow?
    fileprivate static var fixedNow: Date?

    static func runIfRequested(env: AppEnvironment) {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--render-snapshots"), args.count > i + 1 else { return }
        let dir = URL(fileURLWithPath: args[i + 1])
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        isRendering = true

        let s = env.settings
        let saved = (s.prayerLatitude, s.prayerLongitude, s.prayerLocationName, s.calculationMethod)
        let savedQuran = (env.quran.surahNumber, env.quran.ayahNumber)
        env.prayer.setLocation(latitude: 30.0444, longitude: 31.2357, name: "القاهرة")
        s.calculationMethod = .egyptian

        let model = env.notchModel
        // Host the real view in an off-screen window so SwiftUI runs its normal layout and
        // preference passes (ImageRenderer alone does not), and apply the Quran tab's
        // height requests to the layout as the window controller would.
        model.requestExtraHeight = { h in
            print("snapshot: Quran tab requested extra height \(h)")
            // Throwaway ImageRenderer trees report 0 when discarded; each shot resets instead.
            if h > 0 { model.layout.extraHeight = min(h, 900) }
        }
        let host = NSWindow(contentRect: CGRect(x: -20000, y: -20000, width: 700, height: 1000),
                            styleMask: .borderless, backing: .buffered, defer: false)
        host.contentView = NSHostingView(rootView: NotchRootView(model: model))
        host.orderFrontRegardless()
        hostWindow = host
        let notched = NotchLayout(hasNotch: true, notchSize: CGSize(width: 185, height: 32))
        model.layout = notched
        env.quran.loadIfNeeded()

        func prayerLayout() -> NotchLayout { var l = notched; l.wing = NotchLayout.prayerWing; return l }
        let next = env.prayer.next(after: Date())!

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            let shots: [(String, () -> Void)] = [
                ("reminder", { model.compactContent = .azkar; model.state = .reminder }),
                ("azkar", { model.state = .expanded; model.selectedTab = .azkar }),
                ("quran", { model.layout.extraHeight = 0; model.selectedTab = .quran; env.quran.go(surah: 36, ayah: 1) }),
                ("quran-ayah", { model.layout.extraHeight = 0; env.quran.go(surah: 2, ayah: 255) }),
                ("prayer-times", {
                    // Mid-afternoon, so the screenshot shows a daytime highlight and a part-filled bar.
                    let today = env.prayer.fivePrayers(Date())
                    if let dhuhr = today.first(where: { $0.prayer == .dhuhr })?.date,
                       let asr = today.first(where: { $0.prayer == .asr })?.date {
                        fixedNow = dhuhr.addingTimeInterval(asr.timeIntervalSince(dhuhr) * 0.6)
                    }
                    model.layout.extraHeight = 0
                    model.selectedTab = .prayer
                }),
                ("prayer-soon", {
                    fixedNow = nil
                    model.layout = prayerLayout()
                    model.compactContent = .prayer(PrayerEvent(kind: .before, prayer: PrayerTime(prayer: next.prayer, date: Date().addingTimeInterval(14 * 60 + 32)), fireDate: Date()))
                    model.state = .reminder
                }),
                ("prayer-adhan", {
                    model.compactContent = .prayer(PrayerEvent(kind: .adhan, prayer: next, fireDate: next.date))
                }),
                ("no-notch", {
                    model.layout = NotchLayout(hasNotch: false, notchSize: CGSize(width: 28, height: 24))
                    model.compactContent = .azkar
                }),
            ]
            render(shots, index: 0, model: model, dir: dir) {
                s.prayerLatitude = saved.0
                s.prayerLongitude = saved.1
                s.prayerLocationName = saved.2
                s.calculationMethod = saved.3
                env.quran.go(surah: savedQuran.0, ayah: savedQuran.1)
                NSApp.terminate(nil)
            }
        }
    }

    private static func render(_ shots: [(String, () -> Void)], index: Int, model: NotchViewModel,
                               dir: URL, done: @escaping () -> Void) {
        guard index < shots.count else { return done() }
        shots[index].1()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            // Warm-up pass: lets size measurements (e.g. a long ayah) settle first.
            _ = ImageRenderer(content: NotchRootView(model: model)).nsImage
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            let compact = model.state == .reminder
            let canvas = model.layout.canvasSize
            let view = ZStack(alignment: .top) {
                // Stand-in for a desktop wallpaper and menu bar.
                LinearGradient(colors: [Color(red: 0.22, green: 0.20, blue: 0.36), Color(red: 0.12, green: 0.24, blue: 0.33)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Rectangle().fill(.black.opacity(0.18)).frame(height: model.layout.notchSize.height)
                NotchRootView(model: model)
            }
            .frame(width: canvas.width + 80, height: compact ? 90 : canvas.height + 20, alignment: .top)
            .clipped()
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
               let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: dir.appendingPathComponent(shots[index].0 + ".png"))
            }
            render(shots, index: index + 1, model: model, dir: dir, done: done)
        }
    }
}
#endif
