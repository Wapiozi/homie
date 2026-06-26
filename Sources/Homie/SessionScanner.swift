import Foundation

/// Authoritative roster source: ~/.claude/sessions/<pid>.json, which Claude Code
/// maintains per live session (status, pid, cwd) and deletes when the session ends.
/// Drives status, pid, and removal; tokens/model come from JSONLScanner.
final class SessionScanner {
    private let store: AgentStore
    private let dir = ClaudePaths.sessions
    private let queue = DispatchQueue(label: "Homie.sessions")
    private var timer: DispatchSourceTimer?

    private struct Sess: Sendable {
        let sessionId: String
        let cwd: String
        let status: String
        let pid: Int32
        let statusSince: Date
    }

    init(store: AgentStore) { self.store = store }

    func start() {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 0.2, repeating: 1.0)
        t.setEventHandler { [weak self] in self?.scan() }
        t.resume()
        timer = t
    }

    private func scan() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
        var sessions: [Sess] = []
        for url in files where url.pathExtension == "json" {
            guard let data = try? Data(contentsOf: url),
                  let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let sid = o["sessionId"] as? String,
                  let pid = (o["pid"] as? NSNumber)?.int32Value else { continue }
            let cwd = (o["cwd"] as? String) ?? ""
            let status = (o["status"] as? String) ?? "busy"
            let ms = (o["statusUpdatedAt"] as? NSNumber)?.doubleValue ?? 0
            sessions.append(Sess(
                sessionId: sid, cwd: cwd, status: status, pid: pid,
                statusSince: ms > 0 ? Date(timeIntervalSince1970: ms / 1000) : Date()
            ))
        }
        let captured = sessions
        let store = self.store
        Task { @MainActor in SessionScanner.apply(captured, to: store) }
    }

    private static func status(from s: String) -> AgentStatus {
        switch s {
        case "busy":    return .running          // Claude actively working
        case "idle":    return .finished         // done its turn, waiting for you
        case "shell":   return .finished         // dropped to shell — not actively working
        case "waiting": return .waiting
        default:         return .finished
        }
    }

    @MainActor
    private static func apply(_ sessions: [Sess], to store: AgentStore) {
        for s in sessions {
            let project = s.cwd.isEmpty ? String(s.sessionId.prefix(8)) : (s.cwd as NSString).lastPathComponent
            let newStatus = status(from: s.status)
            let wasRunning = store.agent(id: s.sessionId)?.status == .running
            let existed = store.agent(id: s.sessionId) != nil

            store.upsert(id: s.sessionId, project: project, cwd: s.cwd) { a in
                a.status = newStatus
                a.statusSince = s.statusSince     // authoritative (overrides didSet)
                a.pid = s.pid
                if a.cwd.isEmpty, !s.cwd.isEmpty { a.cwd = s.cwd }
                a.lastActivity = max(a.lastActivity, s.statusSince)
            }

            // Ping only on a real finish (busy → idle), not when entering shell.
            if existed, wasRunning, s.status == "idle", let agent = store.agent(id: s.sessionId) {
                store.onFinish?(agent)
            }
        }
        // Remove sessions whose registry file is gone (session closed).
        store.retainOnly(ids: Set(sessions.map { $0.sessionId }))
    }
}
