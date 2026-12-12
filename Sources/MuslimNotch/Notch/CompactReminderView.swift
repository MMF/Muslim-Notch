import SwiftUI

/// The reminder pill. Icons only: tasbeeh (dhikr) on the left wing, Mushaf (Quran) on
/// the right wing, the physical notch in between. When it appears, the icons spring out
/// from behind the notch, the beads ripple once, the Mushaf flips open, and the pill
/// glows once, then everything stays still.
struct CompactReminderView: View {
    let model: NotchViewModel
    @State private var appeared = false
    @State private var beadPhase = 0.0
    @State private var glow = 0.0
    @State private var halo = false

    var body: some View {
        let still = model.reduceMotion
        CompactReminderContent(
            layout: model.layout,
            motion: appeared || still ? 1 : 0,
            visibility: appeared ? 1 : 0,
            beadPhase: beadPhase,
            glow: glow,
            halo: halo ? 1 : 0,
            hoverProgress: model.hover.progress)
        .onAppear(perform: entrance)
        .onChange(of: model.showToken) {
            // Shown again while already visible: replay from the start.
            appeared = false
            beadPhase = 0
            halo = false
            DispatchQueue.main.async(execute: entrance)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Dhikr and Quran reminder")
        .accessibilityHint("Hover for \(Int(model.hover.delay)) seconds, or activate, to open azkar and Quran.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.requestExpand() }
    }

    /// One-shot entrance. Under Reduce Motion: a plain fade, no movement.
    private func entrance() {
        guard !model.reduceMotion else {
            withAnimation(.easeInOut(duration: 0.25)) { appeared = true }
            return
        }
        // Icons spring out slightly after the pill starts widening.
        withAnimation(.spring(response: 0.55, dampingFraction: 0.62).delay(0.12)) { appeared = true }
        // Beads ripple once around the tasbeeh, like counting.
        withAnimation(.easeInOut(duration: 1.1).delay(0.45)) { beadPhase = 1 }
        // Soft halo ring expands from the Mushaf.
        withAnimation(.easeOut(duration: 0.9).delay(0.4)) { halo = true }
        // One glow pulse around the pill.
        withAnimation(.easeOut(duration: 0.5).delay(0.1)) { glow = 1 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            withAnimation(.easeInOut(duration: 1.4)) { glow = 0 }
        }
    }
}

/// The pill's content, drawn purely from animation values (0 → 1), so the live view
/// and the README demo renderer share exactly the same drawing.
struct CompactReminderContent: View {
    let layout: NotchLayout
    /// Icons springing out from behind the notch (may overshoot 1 with the spring).
    var motion: Double
    var visibility: Double
    var beadPhase: Double
    var glow: Double
    var halo: Double
    var hoverProgress: Double

    var body: some View {
        let wing = layout.wing
        HStack(spacing: 0) {
            // Left wing: tasbeeh, with the hover-intent ring around it.
            ZStack {
                HoverRing(progress: hoverProgress)
                TasbeehGlyph(phase: beadPhase)
                    .frame(width: 16, height: 20)
            }
            .frame(width: wing)
            .scaleEffect(0.2 + 0.8 * motion)
            .rotationEffect(.degrees(-120 * (1 - motion)))
            .offset(x: 18 * (1 - motion))      // slides out from the notch
            .opacity(visibility)

            Color.clear.frame(width: layout.notchSize.width)

            // Right wing: Mushaf.
            ZStack {
                Circle()
                    .fill(Theme.gold.opacity(0.22))
                    .frame(width: 22, height: 22)
                    .scaleEffect(0.6 + 0.9 * halo)
                    .opacity(1 - halo)
                // The pages open out from the spine as it appears.
                MushafGlyph(open: 0.05 + 0.95 * motion)
                    .frame(width: 22, height: 19)
            }
            .frame(width: wing)
            .scaleEffect(0.2 + 0.8 * motion)
            .offset(x: -18 * (1 - motion))
            .opacity(visibility)
        }
        .padding(.horizontal, NotchLayout.ear)
        .frame(maxHeight: .infinity)
        .background(alignment: .bottom) {
            // Thin linear hover progress along the bottom edge, in addition to the ring.
            GeometryReader { geo in
                Capsule()
                    .fill(Theme.mint.opacity(0.85))
                    .frame(width: max(0, (geo.size.width - 40) * hoverProgress), height: 2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 1)
                    .opacity(hoverProgress > 0 ? 1 : 0)
            }
        }
        .shadow(color: Theme.mint.opacity(0.55 * glow), radius: 10)
    }
}

/// Hand-drawn tasbeeh: a loop of beads with a tassel. `phase` 0→1 sends a highlight
/// once around the loop; at rest (0 or 1) all beads look the same.
struct TasbeehGlyph: View, Animatable {
    var phase: Double
    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    private let beadCount = 11

    var body: some View {
        Canvas { ctx, size in
            let r = min(size.width, size.height * 0.78) / 2 - 1.6
            let center = CGPoint(x: size.width / 2, y: r + 1.8)
            // Beads from the lower-left, over the top, to the lower-right (gap at the bottom).
            let start = 118.0, end = 422.0
            let head = phase * Double(beadCount + 2) - 1      // moving highlight position
            for i in 0..<beadCount {
                let a = (start + (end - start) * Double(i) / Double(beadCount - 1)) * .pi / 180
                let p = CGPoint(x: center.x + r * cos(a), y: center.y + r * sin(a))
                let lit = max(0, 1 - abs(head - Double(i)) / 1.4) * (phase > 0 && phase < 1 ? 1 : 0)
                let br = 1.45 + 0.9 * lit
                let bead = Path(ellipseIn: CGRect(x: p.x - br, y: p.y - br, width: 2 * br, height: 2 * br))
                ctx.fill(bead, with: .color(lit > 0.05 ? Theme.mint.opacity(0.6 + 0.4 * lit) : Theme.gold))
            }
            // Tassel: a short cord and a teardrop under the gap.
            let top = CGPoint(x: center.x, y: center.y + r + 0.5)
            var cord = Path()
            cord.move(to: top)
            cord.addLine(to: CGPoint(x: top.x, y: top.y + 2.6))
            ctx.stroke(cord, with: .color(Theme.gold), lineWidth: 1.1)
            var tassel = Path()
            tassel.move(to: CGPoint(x: top.x, y: top.y + 2.2))
            tassel.addQuadCurve(to: CGPoint(x: top.x + 1.9, y: top.y + 5.6), control: CGPoint(x: top.x + 2.2, y: top.y + 3.2))
            tassel.addLine(to: CGPoint(x: top.x - 1.9, y: top.y + 5.6))
            tassel.addQuadCurve(to: CGPoint(x: top.x, y: top.y + 2.2), control: CGPoint(x: top.x - 2.2, y: top.y + 3.2))
            ctx.fill(tassel, with: .color(Theme.gold))
        }
        .accessibilityHidden(true)
    }
}

/// Hand-drawn Mushaf: an open book with curved pages and faint lines of text, resting
/// on a rehal (the X-shaped Quran stand). `open` (0...1) spreads the pages from the spine.
struct MushafGlyph: View, Animatable {
    var open: Double
    var animatableData: Double {
        get { open }
        set { open = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            // Drawn on a 22 x 19 design grid, scaled to the frame.
            let sx = size.width / 22, sy = size.height / 19
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * sx, y: y * sy) }
            let gold = Theme.gold
            let deep = Color(red: 0.80, green: 0.60, blue: 0.28)

            // Rehal: two crossed legs under the book.
            var rehal = Path()
            rehal.move(to: pt(3.6, 10.2)); rehal.addLine(to: pt(16.6, 18.2))
            rehal.move(to: pt(18.4, 10.2)); rehal.addLine(to: pt(5.4, 18.2))
            ctx.stroke(rehal, with: .color(deep), style: StrokeStyle(lineWidth: 1.5 * sx, lineCap: .round))

            // Pages. `w` is how far each page reaches out from the spine.
            let spineX: CGFloat = 11, w = CGFloat(max(0.05, min(open, 1.2))) * 9
            for side in [-1.0, 1.0] {
                let d = CGFloat(side)
                let outer = spineX + d * w
                var page = Path()
                page.move(to: pt(spineX, 4.6))
                page.addQuadCurve(to: pt(outer, 2.6), control: pt(spineX + d * w * 0.5, 1.4))
                page.addLine(to: pt(outer, 11.0))
                page.addQuadCurve(to: pt(spineX, 12.6), control: pt(spineX + d * w * 0.5, 10.0))
                page.closeSubpath()
                ctx.fill(page, with: .linearGradient(
                    Gradient(colors: [gold, deep]),
                    startPoint: pt(spineX, 3), endPoint: pt(outer, 12)))

                // Three lines of "text" following the page curve.
                guard open > 0.7 else { continue }
                for k in 0..<3 {
                    let dy = CGFloat(k) * 2.2
                    var line = Path()
                    line.move(to: pt(spineX + d * 1.6, 6.2 + dy))
                    line.addQuadCurve(to: pt(outer - d * 1.4, 4.9 + dy),
                                      control: pt(spineX + d * w * 0.5, 4.3 + dy))
                    ctx.stroke(line, with: .color(.black.opacity(0.45 * min(1, (open - 0.7) / 0.3))),
                               style: StrokeStyle(lineWidth: 0.7 * sx, lineCap: .round))
                }
            }
            // Spine shadow between the pages.
            var spine = Path()
            spine.move(to: pt(spineX, 4.8)); spine.addLine(to: pt(spineX, 12.4))
            ctx.stroke(spine, with: .color(.black.opacity(0.55)), lineWidth: 0.8 * sx)
        }
        .accessibilityHidden(true)
    }
}

/// Circular progress around the tasbeeh that fills during the hover-intent delay.
struct HoverRing: View {
    var progress: Double

    var body: some View {
        ZStack {
            Circle().stroke(Theme.faint, lineWidth: 1.5)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Theme.mint, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 24, height: 24)
        .opacity(progress > 0 ? 1 : 0)
    }
}
