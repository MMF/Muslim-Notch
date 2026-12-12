import SwiftUI

enum Theme {
    static let gold = Color(red: 0.96, green: 0.82, blue: 0.52)
    static let mint = Color(red: 0.42, green: 0.88, blue: 0.68)
    static let text = Color.white.opacity(0.94)
    static let secondary = Color.white.opacity(0.55)
    static let faint = Color.white.opacity(0.12)
}

extension Color {
    /// `Color(hex: 0xA5B4FC)` — 24-bit RGB, sRGB.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}
