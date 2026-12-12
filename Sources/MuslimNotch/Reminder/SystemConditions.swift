import AppKit
import Intents

/// One-shot checks made when a reminder is about to fire (never polled).
enum SystemConditions {

    /// True if the frontmost app has a window covering the whole display: a native
    /// full-screen space, a presentation (Keynote, PowerPoint), or full-screen video.
    /// Window bounds and owner PIDs from CGWindowList need no Screen Recording permission;
    /// only window titles do, and those are not read.
    static func isFullScreenAppActive(on screen: NSScreen) -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              let displayID = screen.displayID
        else { return false }
        let displayBounds = CGDisplayBounds(displayID) // CG (top-left origin) coordinates
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return false }
        for info in windows {
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid == front.processIdentifier,
                  let layer = info[kCGWindowLayer as String] as? Int, layer >= 0,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict)
            else { continue }
            if bounds.insetBy(dx: -1, dy: -1).contains(displayBounds) { return true }
        }
        return false
    }

    // MARK: Focus / Do Not Disturb

    /// Asks once for permission to read the Focus status (the "Share Focus Status" prompt).
    /// Without it, the Focus check simply reports "not focused".
    static func requestFocusAuthorizationIfNeeded() {
        guard INFocusStatusCenter.default.authorizationStatus == .notDetermined else { return }
        INFocusStatusCenter.default.requestAuthorization { _ in }
    }

    /// Best effort: macOS has no fully public "is DND on" API for unsandboxed apps.
    /// Uses INFocusStatusCenter when authorized; otherwise tries the Focus database,
    /// which is only readable if the app was granted Full Disk Access.
    static func isFocusActive() -> Bool {
        if INFocusStatusCenter.default.authorizationStatus == .authorized,
           let focused = INFocusStatusCenter.default.focusStatus.isFocused {
            return focused
        }
        return focusAssertionPresent()
    }

    private static func focusAssertionPresent() -> Bool {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/DoNotDisturb/DB/Assertions.json")
        guard let data = try? Data(contentsOf: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = json["data"] as? [[String: Any]]
        else { return false }
        return entries.contains { entry in
            ((entry["storeAssertionRecords"] as? [Any]) ?? []).isEmpty == false
        }
    }

    static var focusAuthorizationDescription: String {
        switch INFocusStatusCenter.default.authorizationStatus {
        case .authorized: "Focus status: allowed"
        case .denied: "Focus status: denied (System Settings > Privacy & Security > Focus)"
        case .restricted: "Focus status: unavailable on this Mac"
        case .notDetermined: "Focus status: not requested yet"
        @unknown default: "Focus status: unknown"
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
