import Foundation

/// One-time cleanup of the old hook-based plumbing from earlier versions
/// (status now comes from the session registry, so hooks are no longer used).
enum Legacy {
    static func cleanup() {
        let fm = FileManager.default
        let claude = fm.homeDirectoryForCurrentUser.appendingPathComponent(".claude")

        // Remove the old ~/.claude/homy directory (hook script + event files).
        try? fm.removeItem(at: claude.appendingPathComponent("homy"))

        // Strip the old homy hook entries from settings.json.
        let settings = claude.appendingPathComponent("settings.json")
        guard let data = try? Data(contentsOf: settings),
              var root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              var hooks = root["hooks"] as? [String: Any] else { return }

        var changed = false
        for (event, value) in hooks {
            guard var entries = value as? [[String: Any]] else { continue }
            let before = entries.count
            entries.removeAll { entry in
                guard let inner = entry["hooks"] as? [[String: Any]] else { return false }
                return inner.contains { ($0["command"] as? String)?.contains("homy/hook.sh") == true }
            }
            if entries.count != before {
                changed = true
                if entries.isEmpty { hooks.removeValue(forKey: event) } else { hooks[event] = entries }
            }
        }
        guard changed else { return }
        root["hooks"] = hooks
        if let out = try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys]) {
            try? out.write(to: settings, options: .atomic)
        }
    }
}
