import Foundation

/// Locations Homie reads from under ~/.claude.
enum ClaudePaths {
    static var claudeDir: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
    }
    static var projects: URL { claudeDir.appendingPathComponent("projects") }
    static var sessions: URL { claudeDir.appendingPathComponent("sessions") }
}
