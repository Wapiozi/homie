import AppKit
import SwiftUI

/// User preferences, persisted in UserDefaults.
@MainActor
final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    @Published var soundEnabled: Bool { didSet { d.set(soundEnabled, forKey: "soundEnabled") } }
    @Published var soundName: String { didSet { d.set(soundName, forKey: "soundName") } }
    @Published var customSoundPath: String { didSet { d.set(customSoundPath, forKey: "customSoundPath") } }
    @Published var bgAlpha: Double { didSet { d.set(bgAlpha, forKey: "bgAlpha") } }

    static let systemSounds = ["Ping", "Glass", "Hero", "Submarine", "Funk", "Pop",
                               "Purr", "Sosumi", "Tink", "Blow", "Bottle", "Frog", "Morse"]

    private init() {
        soundEnabled = d.object(forKey: "soundEnabled") as? Bool ?? true
        soundName = d.string(forKey: "soundName") ?? "Ping"
        customSoundPath = d.string(forKey: "customSoundPath") ?? ""
        bgAlpha = d.object(forKey: "bgAlpha") as? Double ?? 0.55
    }

    /// Retained so playback isn't cut off.
    private var heldSound: NSSound?

    func playSound() {
        guard soundEnabled else { return }
        if !customSoundPath.isEmpty, let s = NSSound(contentsOfFile: customSoundPath, byReference: true) {
            heldSound = s; s.play(); return
        }
        let s = NSSound(named: NSSound.Name(soundName)) ?? NSSound(named: NSSound.Name("Ping"))
        heldSound = s; s?.play()
    }
}
