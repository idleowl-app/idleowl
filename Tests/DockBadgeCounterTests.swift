import Foundation

@main
private enum DockBadgeCounterTests {
    static func main() {
        expect("1", minimum: 1)
        expect("1,234", minimum: 1_234)
        expect("1.234", minimum: 1_234)
        expect("١٢", minimum: 12)
        expect(" 99+ ", minimum: 99, isLowerBound: true)

        expectIgnored("")
        expectIgnored("0")
        expectIgnored("!")
        expectIgnored("12 messages")
        expectIgnored("+")

        print("DockBadgeCounterTests passed")
    }

    private static func expect(
        _ label: String,
        minimum: Int,
        isLowerBound: Bool = false
    ) {
        let expected = DockBadgeCount(minimum: minimum, isLowerBound: isLowerBound)
        precondition(
            DockBadgeCounter.parseBadgeLabel(label) == expected,
            "Unexpected result for \(label.debugDescription)"
        )
    }

    private static func expectIgnored(_ label: String) {
        precondition(
            DockBadgeCounter.parseBadgeLabel(label) == nil,
            "Expected \(label.debugDescription) to be ignored"
        )
    }
}
