import SwiftUI
import Foundation

/// Root overlay: a thin dot strip (folded) that slides into a translucent panel.
/// The window is fixed-size; only the content moves, so the animation never breaks.
struct OverlayView: View {
    @EnvironmentObject var store: AgentStore
    @EnvironmentObject var overlayState: OverlayState
    @ObservedObject private var settings = Settings.shared
    let onSelect: (Agent) -> Void
    let onHideAll: () -> Void
    let onSettings: () -> Void

    private var collapsed: Bool { overlayState.collapsed }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            // Expanded panel — slides in from the right edge.
            ExpandedPanel(onSelect: onSelect, onHideAll: onHideAll, onSettings: onSettings)
                .frame(width: 300, height: 440)
                .environment(\.colorScheme, .dark)   // light text on dark glass
                .background(
                    ZStack {
                        VisualEffect(material: .hudWindow, alpha: settings.bgAlpha)
                        Color.black.opacity(0.4 * settings.bgAlpha / 0.55)   // scrim scales with opacity
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(.white.opacity(0.12), lineWidth: 1)
                )
                .shadow(color: .black.opacity(collapsed ? 0 : 0.3), radius: 12, x: -4, y: 4)
                .offset(x: collapsed ? 320 : 0)
                .opacity(collapsed ? 0 : 1)

            // Folded dot strip — hugs the right edge. Click to reveal.
            FoldedStrip()
                .frame(width: 22, height: 440, alignment: .top)
                .opacity(collapsed ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .animation(.easeInOut(duration: 0.25), value: collapsed)
    }
}

/// Brand mark: a glowing green dot on a frosted-glass disc.
struct HomieLogo: View {
    var size: CGFloat = 24

    var body: some View {
        ZStack {
            Circle().fill(.ultraThinMaterial)
            Circle()
                .fill(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.02)],
                                     startPoint: .top, endPoint: .bottom))
            Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1)
            Circle()
                .fill(.green)
                .frame(width: size * 0.4, height: size * 0.4)
                .shadow(color: .green.opacity(0.9), radius: size * 0.18)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Folded strip (dots peeking from the edge)

struct FoldedStrip: View {
    @EnvironmentObject var store: AgentStore
    @EnvironmentObject var overlayState: OverlayState
    @State private var hovering = false

    private var agents: [Agent] {
        Array(store.agents.sorted { $0.lastActivity > $1.lastActivity }.prefix(14))
    }

    var body: some View {
        // Clock-driven so the pulse always animates (onAppear+repeatForever is flaky).
        TimelineView(.periodic(from: .now, by: 0.08)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let phase = 0.5 + 0.5 * sin(t * 3.0)   // 0…1 breathing
            VStack {
                VStack(spacing: 7) {
                    ForEach(agents) { agent in
                        let running = agent.status == .running
                        Circle()
                            .fill(agent.status.color)
                            .frame(width: 10, height: 10)
                            .scaleEffect(running ? 1.0 + 0.35 * phase : 1.0)
                            .opacity(running ? 0.5 + 0.5 * (1 - phase) : 1.0)
                            .shadow(color: running ? agent.status.color.opacity(phase) : .clear,
                                    radius: running ? 4 * phase : 0)
                    }
                }
                .padding(.vertical, 7)
                .padding(.horizontal, 5)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(.white.opacity(hovering ? 0.08 : 0))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(.white.opacity(hovering ? 0.3 : 0), lineWidth: 1)
                        )
                )
                Spacer(minLength: 0)
            }
            .padding(.top, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .onTapGesture { overlayState.expand() }   // click the dots to reveal
            .animation(.easeOut(duration: 0.15), value: hovering)
        }
    }
}

// MARK: - Expanded panel

struct ExpandedPanel: View {
    @EnvironmentObject var store: AgentStore
    let onSelect: (Agent) -> Void
    let onHideAll: () -> Void
    let onSettings: () -> Void

    // Attention first, then running, then most-recent.
    private var sorted: [Agent] {
        store.agents.sorted { a, b in
            func rank(_ s: AgentStatus) -> Int { s.needsAttention ? 0 : (s == .running ? 1 : 2) }
            let ra = rank(a.status), rb = rank(b.status)
            return ra != rb ? ra < rb : a.lastActivity > b.lastActivity
        }
    }

    private var runningCount: Int { store.agents.filter { $0.status == .running }.count }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(spacing: 0) {
                header
                if sorted.isEmpty {
                    Spacer()
                    Text("No recent agents").font(.callout).foregroundStyle(.tertiary)
                    Spacer()
                } else {
                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(sorted) { agent in
                                AgentRow(
                                    agent: agent,
                                    now: context.date,
                                    highlighted: agent.id == store.highlightedId
                                        && context.date.timeIntervalSince(store.highlightedAt) < 6
                                )
                                .onTapGesture { onSelect(agent) }
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                    }
                }
                StatsFooter()
            }
        }
    }

    private var header: some View {
        HStack(spacing: 9) {
            HomieLogo(size: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text("HOMIE")
                    .font(.system(size: 16, weight: .black, design: .monospaced))
                    .tracking(4)
                    .foregroundStyle(.white)
                Text(subtitle).font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Spacer()
            headerButton("eye.slash", help: "Hide all Claude windows", action: onHideAll)
            headerButton("gearshape", help: "Settings", action: onSettings)
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var subtitle: String {
        let total = store.agents.count
        if total == 0 { return "no sessions" }
        return "\(runningCount) running · \(total) tracked"
    }

    private func headerButton(_ icon: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .frame(width: 26, height: 26)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white.opacity(0.85))
        .help(help)
    }
}

struct AgentRow: View {
    let agent: Agent
    let now: Date
    var highlighted: Bool = false
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 11) {
            statusDot
            VStack(alignment: .leading, spacing: 2) {
                Text(agent.project)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(agent.activityLine(now: now))
                    .font(.system(size: 11))
                    .foregroundStyle(agent.status.color.opacity(0.95))
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 3) {
                Text(agent.model)
                    .font(.system(size: 9, weight: .medium))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.white.opacity(0.1), in: Capsule())
                    .foregroundStyle(.white.opacity(0.85))
                Text(formatTokens(agent.tokens) + " tok")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(agent.status.color.opacity(highlighted ? 0.18 : 0))
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(.white.opacity(hovering ? 0.10 : 0.04))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(agent.status.color, lineWidth: highlighted ? 1.5 : 0)
                .shadow(color: highlighted ? agent.status.color : .clear, radius: 6)
        )
        .overlay(alignment: .leading) {
            // status accent bar
            RoundedRectangle(cornerRadius: 2)
                .fill(agent.status.color)
                .frame(width: 3)
                .padding(.vertical, 8)
                .opacity(agent.status.needsAttention || agent.status == .running ? 1 : 0.4)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .animation(.easeOut(duration: 0.25), value: highlighted)
    }

    private var statusDot: some View {
        Circle()
            .fill(agent.status.color)
            .frame(width: 9, height: 9)
            .shadow(color: agent.status == .running ? agent.status.color : .clear, radius: 3)
            .padding(.leading, 4)
    }

    private func formatTokens(_ n: Int) -> String {
        n >= 1000 ? String(format: "%.1fk", Double(n) / 1000) : "\(n)"
    }
}

// MARK: - Stats footer

struct StatsFooter: View {
    @EnvironmentObject var store: AgentStore

    var body: some View {
        VStack(spacing: 8) {
            Divider().overlay(.white.opacity(0.08))
            TimelineView(.periodic(from: .now, by: 30)) { ctx in
                if let u = store.usage {
                    VStack(spacing: 7) {
                        UsageBar(label: "session", pct: u.sessionPct, resets: u.sessionResets, now: ctx.date)
                        UsageBar(label: "week", pct: u.weekPct, resets: u.weekResets, now: ctx.date)
                    }
                } else {
                    Text("loading usage…").font(.system(size: 10)).foregroundStyle(.tertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            HStack {
                Spacer()
                Button("Quit Homie") { NSApplication.shared.terminate(nil) }
                    .buttonStyle(.plain).font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
        .padding(.top, 2)
    }
}

struct UsageBar: View {
    let label: String
    let pct: Int
    let resets: Date?
    let now: Date

    private var color: Color { pct >= 90 ? .red : (pct >= 70 ? .orange : .green) }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(label).font(.system(size: 10)).foregroundStyle(.secondary)
                Spacer()
                if let r = resetText { Text(r).font(.system(size: 9)).foregroundStyle(.tertiary) }
                Text("\(pct)%").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.1))
                    Capsule().fill(color)
                        .frame(width: max(3, geo.size.width * min(1, Double(pct) / 100)))
                }
            }
            .frame(height: 4)
        }
    }

    private var resetText: String? {
        guard let resets else { return nil }
        let s = Int(resets.timeIntervalSince(now))
        if s <= 0 { return "resetting" }
        if s < 3600 { return "resets \(s / 60)m" }
        if s < 86400 { return "resets \(s / 3600)h" }
        return "resets \(s / 86400)d"
    }
}
