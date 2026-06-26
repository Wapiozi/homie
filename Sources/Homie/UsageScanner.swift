import Foundation

struct UsageInfo: Sendable {
    var sessionPct: Int
    var sessionResets: Date?
    var weekPct: Int
    var weekResets: Date?
}

/// Polls Claude's /api/oauth/usage endpoint (the same data `/usage` shows) using
/// the OAuth token from the login Keychain. Updates store.usage.
final class UsageScanner {
    private let store: AgentStore
    private let queue = DispatchQueue(label: "Homie.usage")
    private var timer: DispatchSourceTimer?

    init(store: AgentStore) { self.store = store }

    func start() {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 0.5, repeating: 60)   // refresh each minute
        t.setEventHandler { [weak self] in self?.fetch() }
        t.resume()
        timer = t
    }

    /// Read the (auto-refreshed) OAuth access token from the Keychain.
    private func token() -> String? {
        let out = runShell("/usr/bin/security",
                           ["find-generic-password", "-s", "Claude Code-credentials", "-w"])
        guard let data = out.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = o["claudeAiOauth"] as? [String: Any],
              let t = oauth["accessToken"] as? String else { return nil }
        return t
    }

    private func fetch() {
        guard let token = token(),
              let url = URL(string: "https://api.anthropic.com/api/oauth/usage") else { return }
        var req = URLRequest(url: url)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")

        let store = self.store
        URLSession.shared.dataTask(with: req) { data, resp, _ in
            // Ignore errors / rate-limits (429) so they don't overwrite the last good value.
            guard (resp as? HTTPURLResponse)?.statusCode == 200, let data,
                  let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  o["five_hour"] != nil else { return }

            func part(_ key: String) -> (Int, Date?) {
                guard let d = o[key] as? [String: Any] else { return (0, nil) }
                let pct = Int((d["utilization"] as? NSNumber)?.doubleValue.rounded() ?? 0)
                let reset = (d["resets_at"] as? String).flatMap(Self.parseDate)
                return (pct, reset)
            }
            let (sp, sr) = part("five_hour")
            let (wp, wr) = part("seven_day")
            let info = UsageInfo(sessionPct: sp, sessionResets: sr, weekPct: wp, weekResets: wr)
            Task { @MainActor in store.usage = info }
        }.resume()
    }

    nonisolated(unsafe) private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static func parseDate(_ s: String) -> Date? {
        iso.date(from: s) ?? ISO8601DateFormatter().date(from: s)
    }

    private func runShell(_ launchPath: String, _ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: launchPath)
        p.arguments = args
        let pipe = Pipe(); p.standardOutput = pipe; p.standardError = Pipe()
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }
}
