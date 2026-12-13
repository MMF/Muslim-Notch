import SwiftUI
import WidgetKit

/// The widget extension (Contents/PlugIns/MuslimNotchWidgets.appex): desktop and
/// Notification Center widgets for prayer times and azkar.
@main
struct MuslimNotchWidgets: WidgetBundle {
    var body: some Widget {
        PrayerTimesWidget()
        AzkarWidget()
    }
}

/// Colours and fonts shared by both widgets, matching the notch panel's dark look.
enum WidgetStyle {
    static let gold = Color(red: 0.96, green: 0.82, blue: 0.52)
    static let mint = Color(red: 0.42, green: 0.88, blue: 0.68)
    static let secondary = Color.white.opacity(0.55)
    static let faint = Color.white.opacity(0.12)
    /// Arabic-Indic digits for times, timers and counts.
    static let arabicLocale = Locale(identifier: "ar_EG@numbers=arab")

    /// Amiri ships in the extension's Resources/Fonts (ATSApplicationFontsPath);
    /// SwiftUI falls back to the system font if it is missing.
    static func amiri(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "Amiri-Bold" : "Amiri-Regular", size: size)
    }

    static func background(tint: Color) -> some View {
        ZStack {
            Color(red: 0.06, green: 0.06, blue: 0.08)
            LinearGradient(colors: [tint.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom)
        }
    }
}
