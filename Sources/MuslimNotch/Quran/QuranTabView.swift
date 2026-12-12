import SwiftUI

struct QuranTabView: View {
    let model: NotchViewModel
    @State private var jumping = false
    @State private var jumpText = ""
    @FocusState private var jumpFocused: Bool

    private var quran: QuranStore { model.quran }
    private var settings: AppSettings { model.settings }

    var body: some View {
        Group {
            if let error = quran.loadError {
                Text(error).font(.callout).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
            } else if !quran.isLoaded {
                ProgressView().controlSize(.small)
            } else {
                reader
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { quran.loadIfNeeded() }
    }

    private var reader: some View {
        VStack(spacing: 4) {
            header
            // Fixed font size; the panel grows taller to fit long ayahs (see AyahArea).
            AyahArea(model: model) {
                if let surah = quran.currentSurah, let ayah = quran.currentAyah {
                    VStack(spacing: 2) {
                        if ayah.basmala {
                            Text(QuranStore.basmala)
                                .font(FontRegistry.quran(size: max(15, settings.quranFontSize * 0.62)))
                                .foregroundStyle(Theme.gold.opacity(0.9))
                        }
                        AyahText(model: model, text: ayah.text, number: quran.ayahNumber,
                                 fontSize: settings.quranFontSize, showNumber: settings.showAyahNumbers)
                    }
                    .id("\(surah.number):\(quran.ayahNumber)")
                    .transition(PageTransition.make(model))
                }
            }

            PagerControls(model: model) {
                if let surah = quran.currentSurah {
                    Text("آية \(ArabicNumerals.string(quran.ayahNumber)) من \(ArabicNumerals.string(surah.ayahs.count))")
                        .font(FontRegistry.azkar(size: 12))
                        .foregroundStyle(Theme.secondary)
                        .accessibilityLabel("Ayah \(quran.ayahNumber) of \(surah.ayahs.count)")
                }
            }
        }
    }

    private var surahLabel: some View {
        HStack(spacing: 4) {
            Text(quran.currentSurah.map { "سورة \($0.name)" } ?? "")
                .font(FontRegistry.azkar(size: 14, bold: true))
                .foregroundStyle(Theme.gold)
            Text(ArabicNumerals.string(quran.surahNumber))
                .font(.system(size: 10, weight: .semibold))
                .padding(.horizontal, 5).padding(.vertical, 1)
                .background(Capsule().fill(Theme.faint))
                .foregroundStyle(Theme.secondary)
        }
    }

    // MARK: Header: surah picker (right) and jump-to-ayah (left)

    private var header: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(quran.surahs) { s in
                    Button("\(ArabicNumerals.string(s.number)). \(s.name)  —  \(s.transliteration)") {
                        model.stepDirection = s.number >= quran.surahNumber ? 1 : -1
                        withAnimation(model.pageAnimation) { quran.go(surah: s.number, ayah: 1) }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(quran.currentSurah.map { "سورة \($0.name)" } ?? "")
                        .font(FontRegistry.azkar(size: 14, bold: true))
                        .foregroundStyle(Theme.gold)
                    Text(ArabicNumerals.string(quran.surahNumber))
                        .font(.system(size: 10, weight: .semibold))
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(Theme.faint))
                        .foregroundStyle(Theme.secondary)
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Theme.secondary)
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .modifier(SnapshotStandIn(label: surahLabel))
            .accessibilityLabel("Surah \(quran.currentSurah?.transliteration ?? ""), number \(quran.surahNumber). Choose surah")

            Spacer()

            if jumping {
                TextField("رقم الآية", text: $jumpText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .multilineTextAlignment(.center)
                    .frame(width: 64)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.faint))
                    .focused($jumpFocused)
                    .onSubmit(commitJump)
                    .onExitCommand(perform: endJump)
                    .accessibilityLabel("Ayah number")
            }
            IconButton(symbol: jumping ? "checkmark" : "number", label: jumping ? "Go" : "Jump to ayah") {
                jumping ? commitJump() : beginJump()
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    /// Typing needs a key window; the panel becomes key only now, on explicit request.
    private func beginJump() {
        jumpText = ""
        model.requestKeyboard(true)
        withAnimation(model.pageAnimation) { jumping = true }
        DispatchQueue.main.async { jumpFocused = true }
    }

    private func commitJump() {
        let ascii = String(jumpText.map { c in c.wholeNumberValue.map { Character(String($0)) } ?? c })
        if let n = Int(ascii.trimmingCharacters(in: .whitespaces)), let surah = quran.currentSurah {
            let target = min(max(1, n), surah.ayahs.count)
            model.stepDirection = target >= quran.ayahNumber ? 1 : -1
            withAnimation(model.pageAnimation) { quran.go(surah: surah.number, ayah: target) }
        }
        endJump()
    }

    private func endJump() {
        withAnimation(model.pageAnimation) { jumping = false }
        jumpFocused = false
        if !settings.arrowKeysWhileHovering { model.requestKeyboard(false) }
    }
}

/// One ayah, RTL, always at the font size chosen in Settings.
private struct AyahText: View {
    let model: NotchViewModel
    let text: String
    let number: Int
    let fontSize: Double
    let showNumber: Bool

    var body: some View {
        styled(fontSize)
            .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityValue("Ayah \(number)")
    }

    private func styled(_ size: Double) -> some View {
        var content = Text(text).foregroundColor(Theme.text)
        if showNumber {
            // Ayah-end medallion with Arabic-Indic digits, rendered by Amiri Quran.
            content = content + Text(" " + ArabicNumerals.ayahMarker(number)).foregroundColor(Theme.gold)
        }
        return content
            .font(FontRegistry.quran(size: size))
            .lineSpacing(size * 0.35)
            .multilineTextAlignment(.center)
            .environment(\.layoutDirection, .rightToLeft)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 4)
    }
}

/// Hosts the ayah at its natural height and asks the panel to grow (or shrink back to its
/// minimum) so the whole ayah fits. The content sits in a ScrollView that only scrolls
/// when the panel has reached its maximum height.
private struct AyahArea<Content: View>: View {
    let model: NotchViewModel
    @ViewBuilder var content: Content
    @State private var containerHeight: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
    /// The panel's extra height at the moment `containerHeight` was measured, so the two
    /// are always consistent (a stale pair would over-request and make the panel jump).
    @State private var extraAtMeasure: CGFloat = 0

    var body: some View {
        let overflows = contentHeight > containerHeight + 1
        let inner = ZStack { content }
            .background(GeometryReader { g in
                Color.clear.preference(key: AyahHeightKey.self, value: g.size.height)
            })
            // Centred vertically while it fits.
            .frame(maxWidth: .infinity, minHeight: containerHeight)
        Group {
            if DebugSnapshots.isRenderingSnapshot {
                inner.frame(maxHeight: .infinity, alignment: .top)   // ImageRenderer can't draw ScrollView
            } else {
                ScrollView(.vertical, showsIndicators: overflows) { inner }
                    .scrollDisabled(!overflows)
            }
        }
        .background(GeometryReader { g in
            Color.clear
                .onAppear { measured(g.size.height) }
                .onChange(of: g.size.height) { measured(g.size.height) }
        })
        .onPreferenceChange(AyahHeightKey.self) { h in
            contentHeight = h
            report()
        }
        .onChange(of: overflows) { model.innerScrollActive = overflows }
        .onDisappear {
            model.innerScrollActive = false
            model.requestExtraHeight(0)
        }
    }

    /// Extra panel height needed beyond the minimum: whatever the content lacks now,
    /// on top of the extra already granted. Converges in one step.
    private func measured(_ height: CGFloat) {
        containerHeight = height
        extraAtMeasure = model.layout.extraHeight
        report()
    }

    private func report() {
        guard containerHeight > 0, contentHeight > 0 else { return }
        let wanted = extraAtMeasure + (contentHeight - containerHeight)
        model.requestExtraHeight(max(0, wanted.rounded(.up)))
    }
}

private struct AyahHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    // During a page transition both ayahs are present: size for the larger.
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// Debug snapshots only: replaces the AppKit-backed pop-up menu, which ImageRenderer
/// cannot draw, with its plain label.
private struct SnapshotStandIn<Label: View>: ViewModifier {
    let label: Label
    func body(content: Content) -> some View {
        #if DEBUG
        if DebugSnapshots.isRendering { label } else { content }
        #else
        content
        #endif
    }
}
