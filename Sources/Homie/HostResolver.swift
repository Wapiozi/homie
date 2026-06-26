import AppKit
import Darwin

/// Resolves which GUI app hosts a Claude session and brings the right window forward.
enum HostResolver {

    // MARK: process tree

    private static func parentPID(of pid: Int32) -> Int32? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        let result = mib.withUnsafeMutableBufferPointer { sysctl($0.baseAddress, 4, &info, &size, nil, 0) }
        guard result == 0, size > 0 else { return nil }
        let ppid = info.kp_eproc.e_ppid
        return ppid > 0 ? ppid : nil
    }

    /// Walk up from `pid` to the first regular GUI app (terminal or IDE).
    static func resolveHostApp(fromPID pid: Int32) -> NSRunningApplication? {
        var current = pid
        for _ in 0..<24 {
            if let app = NSRunningApplication(processIdentifier: current),
               app.activationPolicy == .regular {
                return app
            }
            guard let parent = parentPID(of: current), parent > 1, parent != current else { break }
            current = parent
        }
        return nil
    }

    // MARK: pid discovery by cwd (fallback when a session's pid isn't known)

    /// Map of cwd → pid for all live `claude` CLI processes (one shell call).
    static func claudePidMap() -> [String: Int32] {
        let script = #"for p in $(pgrep -x claude); do c=$(lsof -a -p $p -d cwd -Fn 2>/dev/null | sed -n 's/^n//p'); echo "$p|$c"; done"#
        let out = runShell("/bin/zsh", ["-c", script])
        var map: [String: Int32] = [:]
        for line in out.split(separator: "\n") {
            let parts = line.split(separator: "|", maxSplits: 1).map(String.init)
            if parts.count == 2, let pid = Int32(parts[0]) { map[parts[1]] = pid }
        }
        return map
    }

    /// Find a running `claude` CLI process whose working directory equals `cwd`.
    static func findClaudePid(cwd: String) -> Int32? {
        guard !cwd.isEmpty else { return nil }
        return claudePidMap()[cwd]
    }

    /// Minimize the window of every host that has a LIVE claude session.
    /// (Minimize, not app-hide, so individual windows can be restored one by one.)
    @MainActor
    static func hideAllHosts(for agents: [Agent]) {
        let map = claudePidMap()
        var done = Set<String>()
        for agent in agents {
            guard let pid = agent.pid ?? map[agent.cwd],
                  let app = resolveHostApp(fromPID: pid) else { continue }
            let project = (agent.cwd as NSString).lastPathComponent
            if done.insert("\(app.processIdentifier)|\(project)").inserted {
                setMinimized(true, appPID: app.processIdentifier, project: project)
            }
        }
    }

    // MARK: raising

    /// Bring the host of `pid` to the front (app-level). Used by notification clicks.
    @discardableResult
    @MainActor
    static func raiseHost(forPID pid: Int32) -> Bool {
        guard let app = resolveHostApp(fromPID: pid) else { return false }
        app.activate()
        return true
    }

    /// Restore + raise the one window for an agent (leaves other windows minimized).
    @discardableResult
    @MainActor
    static func raise(agent: Agent) -> Bool {
        let pid = agent.pid ?? findClaudePid(cwd: agent.cwd)
        guard let pid, let app = resolveHostApp(fromPID: pid) else { return false }
        let project = (agent.cwd as NSString).lastPathComponent
        // Un-minimize + raise just this project's window (leaves others minimized).
        setMinimized(false, appPID: app.processIdentifier, project: project, raise: true)
        app.activate()
        return true
    }

    // MARK: Accessibility-API window control (needs only Accessibility permission)

    /// Precise match: title equals the project, or ends with "— project".
    private static func matches(_ title: String, _ project: String) -> Bool {
        title == project || title.hasSuffix("\u{2014} \(project)")
    }

    private static func windowTitles(appPID: pid_t) -> [AXUIElement] {
        let app = AXUIElementCreateApplication(appPID)
        var ref: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, "AXWindows" as CFString, &ref) == .success,
              let windows = ref as? [AXUIElement] else { return [] }
        return windows
    }

    private static func title(of window: AXUIElement) -> String {
        var ref: CFTypeRef?
        AXUIElementCopyAttributeValue(window, "AXTitle" as CFString, &ref)
        return (ref as? String) ?? ""
    }

    /// Minimize or restore the host app's window(s) matching `project`.
    @MainActor
    private static func setMinimized(_ minimized: Bool, appPID: pid_t, project: String, raise: Bool = false) {
        for window in windowTitles(appPID: appPID) where matches(title(of: window), project) {
            AXUIElementSetAttributeValue(window, "AXMinimized" as CFString,
                                         (minimized ? kCFBooleanTrue : kCFBooleanFalse))
            if raise, !minimized {
                AXUIElementPerformAction(window, "AXRaise" as CFString)
            }
        }
    }

    // MARK: shell helper

    @discardableResult
    private static func runShell(_ launchPath: String, _ args: [String]) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: launchPath)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }
}
