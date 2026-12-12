import AppKit
import CoreText
import SwiftUI

/// Registers the bundled fonts for this process only (nothing is installed system-wide).
enum FontRegistry {
    static let quranFamily = "Amiri Quran"
    static let azkarFamily = "Amiri"

    static func registerBundledFonts() {
        guard let dir = Bundle.main.resourceURL?.appendingPathComponent("Fonts"),
              let urls = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        else { return }
        for url in urls where ["ttf", "otf"].contains(url.pathExtension.lowercased()) {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    /// Quranic font, with a system Arabic fallback if the bundle was run without resources.
    static func quran(size: CGFloat) -> Font {
        NSFont(name: "AmiriQuran-Regular", size: size) != nil
            ? .custom(quranFamily, fixedSize: size)
            : .system(size: size)
    }

    static func azkar(size: CGFloat, bold: Bool = false) -> Font {
        NSFont(name: bold ? "Amiri-Bold" : "Amiri-Regular", size: size) != nil
            ? .custom(bold ? "Amiri-Bold" : "Amiri-Regular", fixedSize: size)
            : .system(size: size, weight: bold ? .semibold : .regular)
    }
}
