// swift-tools-version: 5.9
import PackageDescription

// Resources (fonts, Quran JSON, Info.plist) are NOT declared as SwiftPM resources:
// build.sh copies them into Contents/Resources of a real .app bundle, so the app
// loads them with Bundle.main exactly as an Xcode-built app would.
// build.sh also wraps the MuslimNotchWidgets executable in a WidgetKit extension
// (Contents/PlugIns/MuslimNotchWidgets.appex).
let strict: [SwiftSetting] = [.unsafeFlags(["-warnings-as-errors"], .when(configuration: .release))]

let package = Package(
    name: "MuslimNotch",
    platforms: [.macOS(.v14)],
    targets: [
        // Code shared by the app and the widget extension (prayer-time maths, azkar model).
        .target(
            name: "MuslimNotchCore",
            path: "Sources/MuslimNotchCore",
            swiftSettings: strict
        ),
        .executableTarget(
            name: "MuslimNotch",
            dependencies: ["MuslimNotchCore"],
            path: "Sources/MuslimNotch",
            swiftSettings: strict
        ),
        .executableTarget(
            name: "MuslimNotchWidgets",
            dependencies: ["MuslimNotchCore"],
            path: "Sources/MuslimNotchWidgets",
            swiftSettings: strict,
            // Start in Foundation's extension entry point, as Xcode does for app
            // extensions: it sets up the extension context, then calls our main.
            // Without it the process traps at launch and the widgets never appear.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-e", "-Xlinker", "_NSExtensionMain"])]
        ),
    ]
)
