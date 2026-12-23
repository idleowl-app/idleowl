import Foundation
import os

/// Logs what Idleless does, and why, to the unified log. The README has the commands that show it.
nonisolated enum AppLog {
    enum Category: String {
        case app = "App"
        case power = "Power"
        case input = "Input"
        case accessibility = "Accessibility"
        case dimming = "Dimming"
        case displayActivity = "DisplayActivity"
        case badges = "Badges"
        case settings = "Settings"
        case loginItem = "LoginItem"
    }

    /// The unit tests have no bundle, and so stay out of the app's log.
    private static let subsystem = Bundle.main.bundleIdentifier ?? "idleless-tests"

    static func log(_ category: Category, _ message: String) {
        let message = singleLine(message)
        // macOS keeps notices on disk for `log show`, but the levels below only in memory.
        Logger(subsystem: subsystem, category: category.rawValue).notice("\(message, privacy: .public)")
        DebugSupport.log("[\(category.rawValue)] \(message)")
    }

    /// Some of it is other apps' text, which could otherwise pass for lines of the log.
    static func singleLine(_ message: String) -> String {
        message.split(whereSeparator: \.isNewline).joined(separator: " ")
    }
}
