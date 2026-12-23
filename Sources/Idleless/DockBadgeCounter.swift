import AppKit

nonisolated struct DockBadgeCount: Equatable {
    static let zero = DockBadgeCount(minimum: 0, isLowerBound: false)

    let minimum: Int
    let isLowerBound: Bool

    var displayText: String {
        "\(minimum)\(isLowerBound ? "+" : "")"
    }

    static func + (left: DockBadgeCount, right: DockBadgeCount) -> DockBadgeCount {
        let (sum, overflowed) = left.minimum.addingReportingOverflow(right.minimum)
        return DockBadgeCount(
            minimum: overflowed ? Int.max : sum,
            isLowerBound: left.isLowerBound || right.isLowerBound || overflowed
        )
    }
}

/// Reads the badges of the Dock's app icons through Accessibility.
nonisolated struct DockBadgeCounter {
    private struct DockNotResponding: Error {}

    private static let statusLabelAttribute = "AXStatusLabel"
    private static let maximumTraversalDepth = 8

    /// The badges' total, or nil if the Dock didn't answer. It takes many messages to the Dock, so it
    /// runs off the main thread: a stuck Dock mustn't hold up the input that restores the brightness.
    @concurrent
    func currentCount() async -> DockBadgeCount? {
        guard AXIsProcessTrusted() else { return .zero }
        guard let dock = NSRunningApplication
            .runningApplications(withBundleIdentifier: "com.apple.dock").first else { return nil }

        // For every element: set on the Dock's own, it wouldn't hold for the ones inside.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.25)
        let element = AXUIElementCreateApplication(dock.processIdentifier)
        guard let labels = try? Self.badgeLabels(in: element, depth: 0) else { return nil }
        return Self.total(of: labels)
    }

    static func total(of labels: [String]) -> DockBadgeCount {
        labels.compactMap(parseBadgeLabel).reduce(.zero, +)
    }

    static func parseBadgeLabel(_ label: String) -> DockBadgeCount? {
        var characters = label.trimmingCharacters(in: .whitespacesAndNewlines)[...]
        let isLowerBound = characters.last == "+"
        if isLowerBound { characters.removeLast() }

        let permittedSeparators: Set<Character> = [",", ".", " ", "'", "’", "\u{00A0}", "\u{202F}"]
        var value = 0
        for character in characters {
            if let digit = character.wholeNumberValue, (0...9).contains(digit) {
                let (multiplied, multiplyOverflow) = value.multipliedReportingOverflow(by: 10)
                let (added, addOverflow) = multiplied.addingReportingOverflow(digit)
                if multiplyOverflow || addOverflow {
                    return DockBadgeCount(minimum: Int.max, isLowerBound: true)
                }
                value = added
            } else if !permittedSeparators.contains(character) {
                return nil
            }
        }

        guard value > 0 else { return nil }
        return DockBadgeCount(minimum: value, isLowerBound: isLowerBound)
    }

    private static func badgeLabels(in element: AXUIElement, depth: Int) throws -> [String] {
        guard depth <= maximumTraversalDepth else { return [] }

        if try attribute(kAXRoleAttribute, of: element) as? String == kAXDockItemRole {
            guard try attribute(kAXSubroleAttribute, of: element) as? String == kAXApplicationDockItemSubrole,
                  let label = try attribute(statusLabelAttribute, of: element) as? String else { return [] }
            return [label]
        }

        let children = try attribute(kAXChildrenAttribute, of: element) as? [AXUIElement] ?? []
        return try children.flatMap { try badgeLabels(in: $0, depth: depth + 1) }
    }

    /// Nil for an attribute the element doesn't have. Throws once the Dock stops answering, rather than
    /// waiting for it again at each element left.
    private static func attribute(_ name: String, of element: AXUIElement) throws -> CFTypeRef? {
        var value: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, name as CFString, &value) {
        case .success: return value
        case .cannotComplete: throw DockNotResponding()
        default: return nil
        }
    }
}
