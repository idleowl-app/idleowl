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
        expectIgnored("•")
        expect("99999999999999999999", minimum: .max, isLowerBound: true)

        precondition(DockBadgeCounter.total(of: []) == .zero)
        precondition(DockBadgeCounter.total(of: ["3", "New", "4"]).displayText == "7")
        precondition(DockBadgeCounter.total(of: ["99+", "1"]).displayText == "100+")
        precondition(DockBadgeCounter.total(of: ["\(Int.max)", "1"]) == DockBadgeCount(minimum: .max, isLowerBound: true))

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
