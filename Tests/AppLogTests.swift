@main
private enum AppLogTests {
    static func main() {
        precondition(AppLog.singleLine("first") == "first")
        precondition(
            AppLog.singleLine("a\n2026-01-01 00:00:00.000 [App] b\r\nc") == "a 2026-01-01 00:00:00.000 [App] b c",
            "Another app's text can't start a line of its own"
        )
        print("AppLogTests passed")
    }
}
