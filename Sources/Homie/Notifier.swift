import AppKit
import UserNotifications

/// Wraps UNUserNotificationCenter. Clicking a notification raises the host
/// window of the agent it refers to.
final class Notifier: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = Notifier()

    private let center = UNUserNotificationCenter.current()
    private var authorized = false

    func configure() {
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, _ in
            self?.authorized = granted
        }
    }

    func notify(sessionId: String, title: String, body: String, pid: Int32?) {
        // Play the chosen sound directly (bypasses notification permissions/Focus).
        MainActor.assumeIsolated { Settings.shared.playSound() }

        // Ad-hoc-signed apps are denied UNUserNotificationCenter; fall back to
        // osascript, which shows banners without per-app authorization.
        guard authorized else {
            shellNotify(title: title, body: body)
            return
        }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        var info: [String: Any] = ["sessionId": sessionId]
        if let pid { info["pid"] = Int(pid) }
        content.userInfo = info

        let request = UNNotificationRequest(
            identifier: "Homie-\(sessionId)-\(title.hashValue)",
            content: content,
            trigger: nil
        )
        center.add(request)
    }

    /// Fallback banner via osascript (no per-app permission needed).
    /// Sound is handled separately by Settings.playSound().
    private func shellNotify(title: String, body: String) {
        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "\\", with: "\\\\")
             .replacingOccurrences(of: "\"", with: "\\\"")
        }
        let script = "display notification \"\(esc(body))\" with title \"\(esc(title))\""
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", script]
        do { try p.run() } catch { NSLog("Homie: osascript notify failed: \(error)") }
    }

    // Show banners even while Homie is frontmost.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    // Click → raise the host window.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        if let pid = info["pid"] as? Int {
            Task { @MainActor in HostResolver.raiseHost(forPID: Int32(pid)) }
        }
        completionHandler()
    }
}
