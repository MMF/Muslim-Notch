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
            ZStack {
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
            .frame(maxWidth: .infinity, maxHeight: .infinity)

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

/// One ayah, RTL, never clipped: tries progressively smaller sizes, and only if even
/// the smallest does not fit falls back to scrolling inside the panel.
private struct AyahText: View {
    let model: NotchViewModel
    let text: String
    let number: Int
    let fontSize: Double
    let showNumber: Bool

    var body: some View {
        ViewThatFits(in: .vertical) {
            styled(fontSize)
            styled(fontSize * 0.86)
            styled(fontSize * 0.74)
            styled(fontSize * 0.64)
            styled(fontSize * 0.56)
            ScrollView(.vertical, showsIndicators: false) {
                styled(fontSize * 0.6).padding(.vertical, 4)
            }
            .onAppear { model.innerScrollActive = true }
            .onDisappear { model.innerScrollActive = false }
        }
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
