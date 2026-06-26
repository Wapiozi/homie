import Foundation

/// Tails ~/.claude/projects/**/*.jsonl, incrementally reading new lines to enrich
/// existing agents with token counts and model. Runs on a background queue; applies
/// on the main actor. (Roster/status/pid come from SessionScanner.)
final class JSONLScanner {
    private let store: AgentStore
    private let projectsDir = ClaudePaths.projects
    private let queue = DispatchQueue(label: "Homie.jsonl")
    private var timer: DispatchSourceTimer?

    /// Only consider transcripts touched within this window.
    private let recentWindow: TimeInterval = 60 * 60

    private struct TFile {
        let sessionId: String
        let path: String
        var offset: UInt64 = 0
        var outputTokens: Int = 0
        var model: String = "—"
    }

    private struct Snapshot: Sendable {
        let sessionId: String
        let path: String
        let outputTokens: Int
        let model: String
    }

    private var files: [String: TFile] = [:]   // keyed by path, queue-confined

    init(store: AgentStore) { self.store = store }

    func start() {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 0.4, repeating: 1.5)
        t.setEventHandler { [weak self] in self?.scan() }
        t.resume()
        timer = t
    }

    private func scan() {
        let fm = FileManager.default
        guard let en = fm.enumerator(at: projectsDir,
                                     includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        let cutoff = Date().addingTimeInterval(-recentWindow)
        var snapshots: [Snapshot] = []
        for case let url as URL in en where url.pathExtension == "jsonl" {
            let mod = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            guard let mod, mod > cutoff else { continue }
            if let snap = process(url) { snapshots.append(snap) }
        }
        guard !snapshots.isEmpty else { return }
        let captured = snapshots
        let store = self.store
        Task { @MainActor in JSONLScanner.apply(captured, to: store) }
    }

    /// Incrementally read a file; returns a snapshot only if new data was consumed.
    private func process(_ url: URL) -> Snapshot? {
        let path = url.path
        var state = files[path] ?? TFile(sessionId: url.deletingPathExtension().lastPathComponent, path: path)

        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }

        let end = (try? handle.seekToEnd()) ?? 0
        if end < state.offset { state.offset = 0; state.outputTokens = 0 }  // truncated/rotated
        try? handle.seek(toOffset: state.offset)

        guard let data = try? handle.readToEnd(), !data.isEmpty,
              let lastNL = data.lastIndex(of: 0x0A) else {
            files[path] = state
            return nil
        }

        let consumable = data[..<data.index(after: lastNL)]
        state.offset += UInt64(consumable.count)
        for line in String(decoding: consumable, as: UTF8.self).split(separator: "\n") {
            parse(String(line), into: &state)
        }
        files[path] = state

        return Snapshot(sessionId: state.sessionId, path: state.path,
                        outputTokens: state.outputTokens, model: state.model)
    }

    private func parse(_ line: String, into state: inout TFile) {
        guard let d = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              obj["type"] as? String == "assistant",
              let msg = obj["message"] as? [String: Any] else { return }

        if let model = msg["model"] as? String { state.model = Self.pretty(model) }
        if let usage = msg["usage"] as? [String: Any], let out = usage["output_tokens"] as? NSNumber {
            state.outputTokens += out.intValue
        }
    }

    @MainActor
    private static func apply(_ snaps: [Snapshot], to store: AgentStore) {
        for s in snaps where !s.sessionId.isEmpty {
            store.update(id: s.sessionId) { a in
                a.tokens = max(a.tokens, s.outputTokens)
                if s.model != "—" { a.model = s.model }
                if a.transcriptPath == nil { a.transcriptPath = s.path }
            }
        }
    }

    static func pretty(_ raw: String) -> String {
        let s = raw.lowercased()
        if s.contains("opus")   { return "Opus" }
        if s.contains("sonnet") { return "Sonnet" }
        if s.contains("haiku")  { return "Haiku" }
        if s.contains("fable")  { return "Fable" }
        return raw.isEmpty ? "—" : raw
    }
}
