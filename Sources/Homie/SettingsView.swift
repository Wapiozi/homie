import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @ObservedObject var settings = Settings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Homie settings").font(.title3.bold())

            // Notifications
            VStack(alignment: .leading, spacing: 10) {
                Text("NOTIFICATION SOUND").font(.caption.bold()).foregroundStyle(.secondary)
                Toggle("Play a sound when a session finishes", isOn: $settings.soundEnabled)
                HStack {
                    Picker("Sound", selection: $settings.soundName) {
                        ForEach(Settings.systemSounds, id: \.self) { Text($0).tag($0) }
                    }
                    .frame(width: 200)
                    .disabled(!settings.soundEnabled || !settings.customSoundPath.isEmpty)
                    Button("Test") { settings.playSound() }
                        .disabled(!settings.soundEnabled)
                }
                HStack(spacing: 8) {
                    Button("Choose custom sound…") { chooseCustomSound() }
                    if !settings.customSoundPath.isEmpty {
                        Text((settings.customSoundPath as NSString).lastPathComponent)
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        Button("clear") { settings.customSoundPath = "" }
                            .font(.caption)
                    }
                }
                .disabled(!settings.soundEnabled)
            }

            Divider()

            // Appearance
            VStack(alignment: .leading, spacing: 10) {
                Text("APPEARANCE").font(.caption.bold()).foregroundStyle(.secondary)
                HStack {
                    Text("Panel background opacity")
                    Spacer()
                    Text("\(Int(settings.bgAlpha * 100))%").foregroundStyle(.secondary).monospacedDigit()
                }
                Slider(value: $settings.bgAlpha, in: 0.1...0.95)
            }

            Spacer()
            HStack {
                Spacer()
                Button("Quit Homie") { NSApplication.shared.terminate(nil) }
                    .foregroundStyle(.red)
            }
        }
        .padding(20)
        .frame(width: 380, height: 360)
    }

    private func chooseCustomSound() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            settings.customSoundPath = url.path
        }
    }
}

/// Owns the settings window (Homie is an accessory app, so we manage it manually).
@MainActor
final class SettingsWindowController {
    private var window: NSWindow?

    func show() {
        if window == nil {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 380, height: 360),
                styleMask: [.titled, .closable],
                backing: .buffered, defer: false
            )
            w.title = "Homie"
            w.isReleasedWhenClosed = false
            w.center()
            w.contentView = NSHostingView(rootView: SettingsView())
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
    }
}
