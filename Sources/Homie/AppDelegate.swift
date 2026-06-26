import AppKit
import ApplicationServices
import Combine
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var overlay: OverlayController!
    private let store = AgentStore()
    private var sessionScanner: SessionScanner!
    private var scanner: JSONLScanner!
    private var usageScanner: UsageScanner!
    private let settingsWC = SettingsWindowController()
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        Notifier.shared.configure()
        Legacy.cleanup()
        // Prompt for Accessibility (needed to minimize/raise specific windows).
        // Literal avoids the non-Sendable global kAXTrustedCheckOptionPrompt.
        let opts = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)

        setupStatusItem()
        overlay = OverlayController(
            store: store,
            onSelect: { [weak self] agent in self?.raiseHost(for: agent) },
            onHideAll: { [weak self] in
                guard let self else { return }
                HostResolver.hideAllHosts(for: self.store.agents)
            },
            onSettings: { [weak self] in self?.settingsWC.show() }
        )
        overlay.show()

        // Roster/status/pid from the live session registry; tokens/model from transcripts.
        sessionScanner = SessionScanner(store: store)
        sessionScanner.start()
        scanner = JSONLScanner(store: store)
        scanner.start()
        usageScanner = UsageScanner(store: store)   // real /usage limits via API
        usageScanner.start()

        // Notify + flash + highlight the exact session that finished (busy → idle).
        store.onFinish = { [weak self] agent in
            Notifier.shared.notify(
                sessionId: agent.id,
                title: "✅ \(agent.project) — finished",
                body: "Agent finished its turn.",
                pid: agent.pid
            )
            self?.store.highlight(agent.id)
            self?.overlay.flashAttention()
        }

        store.$agents
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.updateBadge() } }
            .store(in: &cancellables)
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.action = #selector(toggleOverlay(_:))
            button.target = self
        }
        updateBadge()
    }

    @objc private func toggleOverlay(_ sender: Any?) {
        overlay.toggle()
    }

    private func raiseHost(for agent: Agent) {
        if !HostResolver.raise(agent: agent) {
            NSSound.beep()  // couldn't locate a running host for this session
        }
    }

    private func updateBadge() {
        guard let button = statusItem.button else { return }
        let count = store.attentionCount
        button.title = count > 0 ? "Homie \(count)" : "Homie"
    }
}
