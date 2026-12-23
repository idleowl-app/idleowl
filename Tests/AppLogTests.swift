import Foundation

@main
private enum AppLogTests {
    static func main() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("idleless-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("Logs/test.log")
        let log = AppLog(fileURL: url, maximumFileSize: 2000, retainedTailSize: 1000)

        func lines() throws -> [String] {
            log.flush()
            return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
        }
        func attribute(_ key: FileAttributeKey) -> Int? {
            (try? FileManager.default.attributesOfItem(atPath: url.path))?[key] as? Int
        }

        log.log(.app, "first")
        // Another app's text can't start a line of its own.
        log.log(.displayActivity, "a\n2026-01-01 00:00:00.000 [App] b\r\nc")
        var logged = try lines()
        precondition(logged.count == 2)
        precondition(logged[0].hasSuffix(" [App] first"))
        precondition(logged[1].hasSuffix(" [DisplayActivity] a 2026-01-01 00:00:00.000 [App] b c"))
        precondition(attribute(.posixPermissions) == 0o600, "Only the user can read it")

        // Past its limit it keeps the latest whole lines, in the same file, which `tail -f` has open.
        let inode = attribute(.systemFileNumber)
        for number in 1...60 { log.log(.app, "line \(number)") }
        logged = try lines()
        precondition(attribute(.size)! <= 2000)
        precondition(attribute(.systemFileNumber) == inode)
        precondition(logged.contains { $0.contains("Log truncated: dropped ") })
        precondition(logged.last!.hasSuffix(" [App] line 60"))
        precondition(logged.allSatisfy { $0.contains(" [App] ") && $0.hasPrefix("20") }, "No line is cut")

        print("AppLogTests passed")
    }
}
