import Foundation
import os

/// Appends timestamped lines to `~/Library/Logs/Idleless/Idleless.log` and mirrors them to
/// the unified log (subsystem `io.github.klevo.idleless`). The file is trimmed in place
/// once it grows past `maximumFileSize`, keeping the most recent `retainedTailSize`.
final class AppLog {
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

    static let shared = AppLog(fileURL: DebugSupport.logFileURL)
    static let maximumFileSize = 2 * 1024 * 1024
    static let retainedTailSize = 1 * 1024 * 1024
    static let subsystem = "io.github.klevo.idleless"

    // make install prints this same path; keep the two in sync.
    let fileURL: URL

    private let queue = DispatchQueue(label: "\(AppLog.subsystem).log", qos: .utility)
    private let osLogger = Logger(subsystem: AppLog.subsystem, category: "app")
    private let formatter: DateFormatter
    private var hasReportedWriteFailure = false

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? FileManager.default
            .homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/Idleless/Idleless.log")

        formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
    }

    static func log(_ category: Category, _ message: String) {
        shared.log(category, message)
    }

    func log(_ category: Category, _ message: String) {
        let timestamp = formatter.string(from: Date())
        let line = "\(timestamp) [\(category.rawValue)] \(message)\n"
        osLogger.info("[\(category.rawValue, privacy: .public)] \(message, privacy: .public)")
        DebugSupport.log("[\(category.rawValue)] \(message)")
        queue.async { [self] in
            append(line)
        }
    }

    /// Blocks until every line queued so far has reached the file.
    func flush() {
        queue.sync {}
    }

    private func append(_ line: String) {
        do {
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            if !FileManager.default.fileExists(atPath: fileURL.path) {
                FileManager.default.createFile(atPath: fileURL.path, contents: nil)
            }

            let handle = try FileHandle(forWritingTo: fileURL)
            defer { try? handle.close() }
            let size = try handle.seekToEnd()
            try handle.write(contentsOf: Data(line.utf8))

            if size + UInt64(line.utf8.count) > UInt64(Self.maximumFileSize) {
                try handle.close()
                try truncateKeepingTail()
            }
        } catch {
            guard !hasReportedWriteFailure else { return }
            hasReportedWriteFailure = true
            osLogger.error("Could not write log file \(self.fileURL.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    private func truncateKeepingTail() throws {
        let data = try Data(contentsOf: fileURL)
        guard data.count > Self.retainedTailSize else { return }

        var start = data.count - Self.retainedTailSize
        if let newline = data[start...].firstIndex(of: UInt8(ascii: "\n")) {
            start = newline + 1
        }

        let dropped = start
        let marker = "\(formatter.string(from: Date())) [App] Log truncated: dropped "
            + "\(dropped) bytes of older entries (limit \(Self.maximumFileSize) bytes)\n"
        var trimmed = Data(marker.utf8)
        trimmed.append(data[start...])
        try trimmed.write(to: fileURL, options: .atomic)
    }
}
