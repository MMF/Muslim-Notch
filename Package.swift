// swift-tools-version: 5.9
import PackageDescription

// Resources (fonts, Quran JSON, Info.plist) are NOT declared as SwiftPM resources:
// build.sh copies them into Contents/Resources of a real .app bundle, so the app
// loads them with Bundle.main exactly as an Xcode-built app would.
let package = Package(
    name: "MuslimNotch",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "MuslimNotch",
            path: "Sources/MuslimNotch",
            swiftSettings: [.unsafeFlags(["-warnings-as-errors"], .when(configuration: .release))]
        )
    ]
)
