import Foundation
import SwiftUI

enum AgentStatus: String {
    case running
    case finished
    case waiting

    var color: Color {
        switch self {
        case .running:  return .green
        case .finished: return .orange
        case .waiting:  return .yellow
        }
    }

    var label: String {
        switch self {
        case .running:  return "Running"
        case .finished: return "Finished"
        case .waiting:  return "Waiting"
        }
    }

    /// States that want the user's attention (badge + highlight).
    var needsAttention: Bool { self == .finished || self == .waiting }
}

struct Agent: Identifiable {
    let id: String          // Claude session id
    var project: String     // basename of cwd
    var cwd: String
    var status: AgentStatus {
        didSet { if status != oldValue { statusSince = Date() } }
    }
    var model: String
    var tokens: Int         // cumulative output tokens this session
    var lastActivity: Date
    var statusSince: Date = Date()
    var pid: Int32?         // host pid, for click-to-raise / hide
    var transcriptPath: String?

    /// Live one-liner: "working for 2m 13s", "idle for 45s", etc.
    func activityLine(now: Date) -> String {
        let sinceStatus = Int(max(0, now.timeIntervalSince(statusSince)))
        let sinceActivity = Int(max(0, now.timeIntervalSince(lastActivity)))
        switch status {
        case .running:  return "working for \(Self.fmt(sinceStatus))"
        case .waiting:  return "waiting \(Self.fmt(sinceStatus))"
        case .finished: return "idle for \(Self.fmt(sinceActivity))"
        }
    }

    static func fmt(_ s: Int) -> String {
        if s < 60   { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m \(s % 60)s" }
        return "\(s / 3600)h \((s % 3600) / 60)m"
    }
}

/// In-memory roster of agents, fed by SessionScanner (status/pid) and
/// JSONLScanner (tokens/model). Rendered by the menu bar and overlay.
@MainActor
final class AgentStore: ObservableObject {
    @Published var agents: [Agent] = []
    @Published var usage: UsageInfo?

    /// The session that just finished, briefly highlighted in the panel.
    @Published var highlightedId: String?
    var highlightedAt: Date = .distantPast

    /// Called when an agent transitions to finished (notify + flash + highlight).
    var onFinish: ((Agent) -> Void)?

    func highlight(_ id: String) {
        highlightedAt = Date()
        highlightedId = id
    }

    var attentionCount: Int {
        agents.filter { $0.status.needsAttention }.count
    }

    private func index(of id: String) -> Int? {
        agents.firstIndex { $0.id == id }
    }

    /// Insert or mutate an agent by session id.
    @discardableResult
    func upsert(id: String, project: String, cwd: String, _ mutate: (inout Agent) -> Void) -> Agent {
        if let i = index(of: id) {
            mutate(&agents[i])
            return agents[i]
        }
        var agent = Agent(id: id, project: project, cwd: cwd,
                          status: .running, model: "—", tokens: 0, lastActivity: Date())
        mutate(&agent)
        agents.append(agent)
        agents.sort { $0.lastActivity > $1.lastActivity }
        return agent
    }

    /// Update an existing agent only (no insert).
    func update(id: String, _ mutate: (inout Agent) -> Void) {
        if let i = index(of: id) { mutate(&agents[i]) }
    }

    /// Drop agents whose id isn't in the live set (session closed).
    func retainOnly(ids: Set<String>) {
        let before = agents.count
        agents.removeAll { !ids.contains($0.id) }
        if agents.count != before { objectWillChange.send() }
    }

    func agent(id: String) -> Agent? {
        index(of: id).map { agents[$0] }
    }
}
