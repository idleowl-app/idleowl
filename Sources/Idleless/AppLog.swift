import Foundation
import os
import Synchronization

/// Appends timestamped lines to `~/Library/Logs/Idleless/Idleless.log` and mirrors them to
/// the unified log (subsystem `io.github.klevo.idleless`). The file is trimmed in place
/// once it grows past `maximumFileSize`, keeping the most recent `retainedTailSize`.
nonisolated final class AppLog: Sendable {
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
    private static let subsystem = "io.github.klevo.idleless"

    // make install prints this same path; keep the two in sync.
    let fileURL: URL

    private let maximumFileSize: Int
    private let retainedTailSize: Int
    private let queue = DispatchQueue(label: "\(AppLog.subsystem).log", qos: .utility)
    private let osLogger = Logger(subsystem: AppLog.subsystem, category: "app")
    private let formatter: DateFormatter
    private let hasReportedWriteFailure = Mutex(false)

    init(fileURL: URL? = nil, maximumFileSize: Int = 2 * 1024 * 1024, retainedTailSize: Int = 1024 * 1024) {
        self.fileURL = fileURL ?? FileManager.default
            .homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/Idleless/Idleless.log")
        self.maximumFileSize = maximumFileSize
        self.retainedTailSize = retainedTailSize

        formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
    }

    static func log(_ category: Category, _ message: String) {
        shared.log(category, message)
    }

    func log(_ category: Category, _ message: String) {
        // Some of it is other apps' text, which could otherwise pass for lines of the log.
        let message = message.split(whereSeparator: \.isNewline).joined(separator: " ")
        let line = "\(formatter.string(from: Date())) [\(category.rawValue)] \(message)\n"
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
            let files = FileManager.default
            try files.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if !files.fileExists(atPath: fileURL.path) {
                // It names the apps in use, which is nobody else's business.
                files.createFile(atPath: fileURL.path, contents: nil, attributes: [.posixPermissions: 0o600])
            }

            let handle = try FileHandle(forUpdating: fileURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: Data(line.utf8))
            let size = try handle.offset()
            if size > UInt64(maximumFileSize) {
                try trim(handle, size: size)
            }
        } catch {
            let isFirst = hasReportedWriteFailure.withLock { reported in
                defer { reported = true }
                return !reported
            }
            guard isFirst else { return }
            osLogger.error("Could not write log file \(self.fileURL.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Rewrites the file itself rather than replacing it, so that `tail -f` goes on following it.
    private func trim(_ handle: FileHandle, size: UInt64) throws {
        try handle.seek(toOffset: size - UInt64(retainedTailSize))
        var tail = try handle.readToEnd() ?? Data()
        if let newline = tail.firstIndex(of: UInt8(ascii: "\n")) {
            tail = tail[(newline + 1)...]
        }
        let marker = "\(formatter.string(from: Date())) [App] Log truncated: dropped "
            + "\(size - UInt64(tail.count)) bytes of older entries (limit \(maximumFileSize) bytes)\n"
        try handle.truncate(atOffset: 0)
        try handle.write(contentsOf: Data(marker.utf8) + tail)
    }
}
