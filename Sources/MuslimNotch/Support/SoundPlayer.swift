import AppKit

enum SoundPlayer {
    /// Soft built-in system sounds the user can pick from.
    static let choices = ["Tink", "Glass", "Pop", "Purr", "Bottle", "Morse"]

    static func play(_ name: String, volume: Float = 0.35) {
        guard let sound = NSSound(named: NSSound.Name(name)) else { return }
        sound.volume = volume
        sound.play()
    }
}
