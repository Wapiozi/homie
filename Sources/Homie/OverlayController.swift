import AppKit
import Combine
import SwiftUI

/// Content view for the overlay. The window is a fixed size, but only the right
/// `stripWidth` is interactive when collapsed — the rest is click-through (hitTest
/// returns nil) and hover is tracked only over the visible region. This keeps the
/// window from ever resizing, so the unfold animation can't break.
final class HoverView: NSView {
    var onHoverChange: ((Bool) -> Void)?
    var stripWidth: CGFloat = 22
    var collapsed = true {
        didSet { if collapsed != oldValue { updateTrackingAreas() } }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        let rect = collapsed
            ? NSRect(x: bounds.width - stripWidth, y: 0, width: stripWidth, height: bounds.height)
            : bounds
        addTrackingArea(NSTrackingArea(rect: rect, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard collapsed else { return super.hitTest(point) }
        let local = convert(point, from: superview)
        // Only the right-edge strip is interactive when folded; rest passes through.
        return local.x >= bounds.width - stripWidth ? super.hitTest(point) : nil
    }

    override func mouseEntered(with event: NSEvent) { onHoverChange?(true) }
    override func mouseExited(with event: NSEvent) { onHoverChange?(false) }
}

/// Shared UI state for the overlay.
@MainActor
final class OverlayState: ObservableObject {
    @Published var collapsed = true   // starts hidden in the border
    private var collapseWork: DispatchWorkItem?

    /// Hover only keeps an already-open panel open / schedules collapse on exit.
    /// Expansion is click-driven (see `expand()`), so hovering the edge won't unfold.
    func hover(_ inside: Bool) {
        collapseWork?.cancel(); collapseWork = nil
        if !inside, !collapsed { scheduleCollapse(after: 0.4) }
    }

    func expand() {
        collapseWork?.cancel(); collapseWork = nil
        collapsed = false
    }

    /// Briefly unfold to draw attention (notification), then auto-collapse.
    func flashExpand(for seconds: Double) {
        collapseWork?.cancel(); collapseWork = nil
        collapsed = false
        scheduleCollapse(after: seconds)
    }

    private func scheduleCollapse(after: Double) {
        let work = DispatchWorkItem { [weak self] in self?.collapsed = true }
        collapseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + after, execute: work)
    }
}

/// Near-invisible overlay docked flush to the right screen edge.
@MainActor
final class OverlayController {
    private var panel: NSPanel!
    private weak var hoverView: HoverView?
    private let store: AgentStore
    private let state = OverlayState()
    private let onSelect: (Agent) -> Void
    private let onHideAll: () -> Void
    private let onSettings: () -> Void
    private var cancellables = Set<AnyCancellable>()
    private var lastAttention = 0

    private let windowSize = CGSize(width: 300, height: 440)
    private let stripWidth: CGFloat = 22

    init(store: AgentStore, onSelect: @escaping (Agent) -> Void,
         onHideAll: @escaping () -> Void, onSettings: @escaping () -> Void) {
        self.store = store
        self.onSelect = onSelect
        self.onHideAll = onHideAll
        self.onSettings = onSettings
        buildPanel()

        state.$collapsed
            .removeDuplicates()
            .sink { [weak self] collapsed in self?.hoverView?.collapsed = collapsed }
            .store(in: &cancellables)

        store.$agents
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.onAgentsChanged() }
            .store(in: &cancellables)
    }

    private func buildPanel() {
        let root = OverlayView(onSelect: onSelect, onHideAll: onHideAll, onSettings: onSettings)
            .environmentObject(store)
            .environmentObject(state)

        let container = HoverView()
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor
        container.stripWidth = stripWidth
        container.onHoverChange = { [weak self] inside in self?.state.hover(inside) }
        self.hoverView = container

        let hosting = NSHostingView(rootView: root)
        hosting.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: container.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])

        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: windowSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false   // shadow is drawn by the SwiftUI card only when expanded
        panel.acceptsMouseMovedEvents = true
        panel.contentView = container

        self.panel = panel
        place()
    }

    private func onAgentsChanged() {
        let attention = store.attentionCount
        if attention > lastAttention { state.flashExpand(for: 4) }
        lastAttention = attention
    }

    private func place() {
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let vf = screen?.visibleFrame else { return }
        panel.setFrame(
            NSRect(x: vf.maxX - windowSize.width, y: vf.maxY - windowSize.height - 8,
                   width: windowSize.width, height: windowSize.height),
            display: true
        )
    }

    /// Briefly unfold to flag attention (a guaranteed-visible notification cue).
    func flashAttention() { state.flashExpand(for: 4) }

    func show() { panel.orderFrontRegardless() }

    func toggle() {
        if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
    }
}
