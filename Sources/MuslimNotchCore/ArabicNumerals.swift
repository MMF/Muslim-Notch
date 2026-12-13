import Foundation

public enum ArabicNumerals {
    private static let digits: [Character] = ["٠", "١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩"]

    /// 123 -> "١٢٣" (Arabic-Indic digits).
    public static func string(_ n: Int) -> String { convertDigits(String(n)) }

    /// Replaces ASCII digits in any string, e.g. "2:05" -> "٢:٠٥".
    public static func convertDigits(_ s: String) -> String {
        String(s.map { c in c.isASCII ? (c.wholeNumberValue.map { digits[$0] } ?? c) : c })
    }

    /// Ornamental end-of-ayah marker. In Amiri Quran, U+06DD followed by digits
    /// renders as a single glyph with the number drawn inside the medallion.
    public static func ayahMarker(_ n: Int) -> String { "\u{06DD}" + string(n) }
}
