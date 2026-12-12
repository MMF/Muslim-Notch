#if DEBUG
import AppKit
import SwiftUI

/// Debug-only: `MuslimNotch --render-demo <dir>` writes the frames of the README's
/// animated demo (reminder appears → pointer hovers → panel opens → tabs → collapse)
/// as numbered PNGs, then quits. ImageRenderer only captures end states, so each frame
/// is drawn from explicit values computed with the same spring curves the app uses.
/// Assemble with ffmpeg (see README).
enum DebugDemo {
    static let fps = 20.0
    /// Same size as the static README screenshots (608 × 324 pt at 2x).
    static let size = CGSize(width: 608, height: 324)

    static func runIfRequested(env: AppEnvironment) {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--render-demo"), args.count > i + 1 else { return }
        let dir = URL(fileURLWithPath: args[i + 1])
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        DebugSnapshots.isRendering = true

        // Temporary demo state, restored before quitting.
        let s = env.settings
        let saved = (s.prayerLatitude, s.prayerLongitude, s.prayerLocationName, s.calculationMethod)
        let savedQuran = (env.quran.surahNumber, env.quran.ayahNumber)
        env.prayer.setLocation(latitude: 30.0444, longitude: 31.2357, name: "القاهرة")
        s.calculationMethod = .egyptian
        env.quran.loadIfNeeded()

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            env.quran.go(surah: 1, ayah: 2)
            let today = env.prayer.fivePrayers(Date())
            if let dhuhr = today.first(where: { $0.prayer == .dhuhr })?.date,
               let asr = today.first(where: { $0.prayer == .asr })?.date {
                DebugSnapshots.fixedNow = dhuhr.addingTimeInterval(asr.timeIntervalSince(dhuhr) * 0.6)
            }
            let layout = NotchLayout(hasNotch: true, notchSize: CGSize(width: 185, height: 32))
            let model = env.notchModel
            model.layout = layout
            model.state = .expanded

            // The three tabs as finished panels, cross-faded during tab switches.
            var panels: [PanelTab: NSImage] = [:]
            for tab in [PanelTab.azkar, .quran, .prayer] {
                model.selectedTab = tab
                let r = ImageRenderer(content: ExpandedPanelView(model: model)
                    .frame(width: layout.expandedSize.width, height: layout.expandedSize.height)
                    .environment(\.colorScheme, .dark))
                r.scale = 2
                panels[tab] = r.nsImage
            }

            let story = Storyboard(layout: layout)
            let count = Int((story.duration * fps).rounded())
            for f in 0..<count {
                let frame = story.frame(at: Double(f) / fps, panels: panels)
                let r = ImageRenderer(content: frame)
                r.scale = 2
                if let tiff = r.nsImage?.tiffRepresentation,
                   let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                    try? png.write(to: dir.appendingPathComponent(String(format: "f%04d.png", f)))
                }
            }
            print("demo: wrote \(count) frames at \(Int(fps)) fps to \(dir.path)")

            DebugSnapshots.fixedNow = nil
            s.prayerLatitude = saved.0
            s.prayerLongitude = saved.1
            s.prayerLocationName = saved.2
            s.calculationMethod = saved.3
            env.quran.go(surah: savedQuran.0, ayah: savedQuran.1)
            NSApp.terminate(nil)
        }
    }
}

// MARK: - Timeline

private struct Storyboard {
    let layout: NotchLayout

    // Key times (seconds).
    let show = 0.6            // reminder appears
    let cursorIn = 2.8        // pointer starts moving towards the pill
    let hoverStart = 3.6      // pointer reaches the pill; hover ring starts filling
    var expandAt: Double { hoverStart + 2.0 }   // default 2 s hover intent
    var quranClick: Double { expandAt + 3.0 }
    var prayerClick: Double { quranClick + 2.6 }
    var leaveAt: Double { prayerClick + 2.8 }   // pointer leaves the panel
    var collapseAt: Double { leaveAt + 0.5 + 0.3 }  // after the 300 ms grace delay
    var duration: Double { collapseAt + 1.6 }

    // Pointer positions (top-left origin, points).
    let offscreen = CGPoint(x: 560, y: 300)
    var onPill: CGPoint { CGPoint(x: DebugDemo.size.width / 2 + layout.notchSize.width / 2 + 34, y: 15) }
    let onDhikr = CGPoint(x: 330, y: 150)
    let quranTab = CGPoint(x: 139, y: 16)
    let prayerTab = CGPoint(x: 101, y: 16)
    let outside = CGPoint(x: 360, y: 312)

    func frame(at t: Double, panels: [PanelTab: NSImage]) -> DemoFrame {
        let idle = layout.idleSize, compact = layout.compactSize, expanded = layout.expandedSize

        // Island: idle → compact → expanded → idle, with the app's springs.
        let a = Curve.spring(t - show, response: 0.42, damping: 0.8)
        let e = Curve.spring(t - expandAt, response: 0.42, damping: 0.8)
        let c = Curve.spring(t - collapseAt, response: 0.36, damping: 0.9)
        var island = lerp(idle, compact, a)
        var radius = 8 + 4 * a
        if t >= expandAt { island = lerp(compact, expanded, e); radius = 12 + 14 * e }
        if t >= collapseAt { island = lerp(expanded, idle, c); radius = 26 - 18 * c }

        // Pill content (CompactReminderView.entrance timings).
        let local = t - show
        let motion = Curve.spring(local - 0.12, response: 0.55, damping: 0.62)
        let glowUp = Curve.easeOut((local - 0.1) / 0.5)
        let glow = local < 0.7 ? glowUp : 1 - Curve.easeInOut((local - 0.7) / 1.4)
        let hover = t < expandAt ? Curve.clamp((t - hoverStart) / 2.0) : 0
        let compactOpacity = t < show ? 0 : (t < expandAt ? Curve.clamp(a) : 1 - Curve.clamp(e))
        let content = CompactReminderContent(
            layout: layout, motion: motion, visibility: Curve.clamp(motion),
            beadPhase: Curve.easeInOut((local - 0.45) / 1.1),
            glow: max(0, glow), halo: Curve.easeOut((local - 0.4) / 0.9),
            hoverProgress: hover)

        // Panel: opens with scale 0.92 → 1 + fade (the expanded view's transition).
        var panelOpacity = 0.0, panelScale = 0.92
        if t >= expandAt { panelOpacity = Curve.clamp(e); panelScale = 0.92 + 0.08 * e }
        // Fade a little faster than the island shrinks so content never hangs outside it.
        if t >= collapseAt { panelOpacity = 1 - Curve.clamp(1.6 * c); panelScale = 1 - 0.08 * c }

        // Tabs: azkar → quran → prayer, sliding 36 pt and cross-fading (PageTransition).
        var layers: [DemoFrame.PanelLayer] = []
        func swap(_ from: PanelTab, _ to: PanelTab, at click: Double) -> Bool {
            guard t >= click else { return false }
            let x = Curve.clamp(Curve.spring(t - click, response: 0.35, damping: 0.86))
            if x < 1, let old = panels[from] { layers.append(.init(image: old, opacity: 1 - x, offset: 36 * x)) }
            if let new = panels[to] { layers.append(.init(image: new, opacity: x, offset: -36 * (1 - x))) }
            return true
        }
        if !swap(.quran, .prayer, at: prayerClick), !swap(.azkar, .quran, at: quranClick), let azkar = panels[.azkar] {
            layers.append(.init(image: azkar, opacity: 1, offset: 0))
        }

        // Pointer path, with a press at each tab click.
        var cursor: CGPoint? = nil
        var press = 1.0, cursorOpacity = 1.0
        if t >= cursorIn {
            cursor = path(t, [(cursorIn, offscreen), (hoverStart, onPill),
                              (expandAt + 0.8, onPill), (expandAt + 1.6, onDhikr),
                              (quranClick - 0.6, onDhikr), (quranClick, quranTab),
                              (prayerClick - 0.6, quranTab), (prayerClick, prayerTab),
                              (leaveAt, prayerTab), (leaveAt + 0.5, outside)])
            for click in [quranClick, prayerClick] where t >= click && t < click + 0.18 { press = 0.82 }
            cursorOpacity = 1 - Curve.clamp((t - (duration - 0.6)) / 0.4)
        }

        return DemoFrame(layout: layout, island: island, radius: radius,
                         islandShadow: t >= expandAt ? Curve.clamp(t >= collapseAt ? 1 - c : e) : 0,
                         content: content, contentOpacity: compactOpacity,
                         layers: layers, panelOpacity: panelOpacity, panelScale: panelScale,
                         cursor: cursor, cursorScale: press, cursorOpacity: cursorOpacity)
    }

    /// Piecewise eased movement between (time, point) keys.
    private func path(_ t: Double, _ keys: [(Double, CGPoint)]) -> CGPoint {
        guard t > keys[0].0 else { return keys[0].1 }
        for (k0, k1) in zip(keys, keys.dropFirst()) where t <= k1.0 {
            let x = Curve.easeInOut((t - k0.0) / (k1.0 - k0.0))
            return CGPoint(x: k0.1.x + (k1.1.x - k0.1.x) * x, y: k0.1.y + (k1.1.y - k0.1.y) * x)
        }
        return keys.last!.1
    }

    private func lerp(_ a: CGSize, _ b: CGSize, _ x: Double) -> CGSize {
        CGSize(width: a.width + (b.width - a.width) * x, height: a.height + (b.height - a.height) * x)
    }
}

private enum Curve {
    static func clamp(_ x: Double) -> Double { min(max(x, 0), 1) }
    static func easeOut(_ x: Double) -> Double { let c = clamp(x); return 1 - (1 - c) * (1 - c) }
    static func easeInOut(_ x: Double) -> Double { let c = clamp(x); return c * c * (3 - 2 * c) }

    /// SwiftUI's spring(response:dampingFraction:) step response from 0 to 1.
    static func spring(_ t: Double, response: Double, damping: Double) -> Double {
        guard t > 0 else { return 0 }
        let w0 = 2 * Double.pi / response
        if damping >= 1 { return 1 - (1 + w0 * t) * exp(-w0 * t) }
        let wd = w0 * sqrt(1 - damping * damping)
        return 1 - exp(-damping * w0 * t) * (cos(wd * t) + damping * w0 / wd * sin(wd * t))
    }
}

// MARK: - One frame

struct DemoFrame: View {
    struct PanelLayer {
        let image: NSImage
        let opacity: Double
        let offset: Double
    }

    let layout: NotchLayout
    let island: CGSize
    let radius: Double
    let islandShadow: Double
    let content: CompactReminderContent
    let contentOpacity: Double
    let layers: [PanelLayer]
    let panelOpacity: Double
    let panelScale: Double
    let cursor: CGPoint?
    let cursorScale: Double
    let cursorOpacity: Double

    var body: some View {
        let expanded = layout.expandedSize
        ZStack(alignment: .top) {
            // Same wallpaper and menu-bar stand-in as the static screenshots.
            LinearGradient(colors: [Color(red: 0.22, green: 0.20, blue: 0.36), Color(red: 0.12, green: 0.24, blue: 0.33)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Rectangle().fill(.black.opacity(0.18)).frame(height: layout.notchSize.height)

            ZStack(alignment: .top) {
                NotchShape(topRadius: NotchLayout.ear, bottomRadius: radius)
                    .fill(Color.black)
                    .frame(width: island.width, height: island.height)
                    .shadow(color: .black.opacity(0.35 * islandShadow), radius: 12, y: 6)
                content
                    .frame(width: layout.compactSize.width, height: layout.compactSize.height)
                    .opacity(contentOpacity)
                ZStack {
                    ForEach(Array(layers.enumerated()), id: \.offset) { _, layer in
                        Image(nsImage: layer.image)
                            .resizable()
                            .frame(width: expanded.width, height: expanded.height)
                            .offset(x: layer.offset)
                            .opacity(layer.opacity)
                    }
                }
                .frame(width: expanded.width, height: expanded.height)
                .clipShape(NotchShape(topRadius: NotchLayout.ear, bottomRadius: 26))
                .scaleEffect(panelScale, anchor: .top)
                .opacity(panelOpacity)
            }
            .environment(\.colorScheme, .dark)
        }
        .frame(width: DebugDemo.size.width, height: DebugDemo.size.height, alignment: .top)
        .overlay(alignment: .topLeading) {
            if let cursor {
                PointerShape()
                    .fill(Color.white)
                    .overlay(PointerShape().stroke(Color.black, lineWidth: 1))
                    .frame(width: 12, height: 19)
                    .shadow(color: .black.opacity(0.4), radius: 1.5, y: 1)
                    .scaleEffect(cursorScale, anchor: .topLeading)
                    .offset(x: cursor.x, y: cursor.y)
                    .opacity(cursorOpacity)
            }
        }
        .clipped()
    }
}

/// The classic macOS arrow pointer; its tip (the hotspot) is the top-left corner.
private struct PointerShape: Shape {
    func path(in r: CGRect) -> Path {
        let sx = r.width / 12, sy = r.height / 19
        let pts: [(CGFloat, CGFloat)] = [(0, 0), (0, 15.5), (3.6, 12.2), (6.2, 18.2), (8.6, 17.2), (6.1, 11.4), (10.8, 11.4)]
        var p = Path()
        p.move(to: CGPoint(x: r.minX + pts[0].0 * sx, y: r.minY + pts[0].1 * sy))
        for (x, y) in pts.dropFirst() { p.addLine(to: CGPoint(x: r.minX + x * sx, y: r.minY + y * sy)) }
        p.closeSubpath()
        return p
    }
}
#endif
