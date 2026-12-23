import AppKit
import ApplicationServices

struct DockBadgeCount: Equatable {
    static let zero = DockBadgeCount(minimum: 0, isLowerBound: false)

    let minimum: Int
    let isLowerBound: Bool

    var displayText: String {
        "\(minimum)\(isLowerBound ? "+" : "")"
    }
}

final class DockBadgeCounter {
    private let statusLabelAttribute = "AXStatusLabel" as CFString
    private let maximumTraversalDepth = 8

    func currentCount() -> DockBadgeCount {
        guard AXIsProcessTrusted(),
              let dock = NSRunningApplication.runningApplications(
                withBundleIdentifier: "com.apple.dock"
              ).first else {
            return .zero
        }

        let dockElement = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(dockElement, 0.25)

        var labels: [String] = []
        collectBadgeLabels(from: dockElement, depth: 0, into: &labels)
        return labels.reduce(into: .zero) { total, label in
            guard let badge = Self.parseBadgeLabel(label) else { return }
            let (sum, overflowed) = total.minimum.addingReportingOverflow(badge.minimum)
            total = DockBadgeCount(
                minimum: overflowed ? Int.max : sum,
                isLowerBound: total.isLowerBound || badge.isLowerBound || overflowed
            )
        }
    }

    static func parseBadgeLabel(_ label: String) -> DockBadgeCount? {
        var characters = Array(label.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !characters.isEmpty else { return nil }

        let isLowerBound = characters.last == "+"
        if isLowerBound { characters.removeLast() }
        guard !characters.isEmpty else { return nil }

        let permittedSeparators: Set<Character> = [",", ".", " ", "'", "’", "\u{00A0}"]
        var value = 0
        var foundDigit = false

        for character in characters {
            if let digit = character.wholeNumberValue, (0...9).contains(digit) {
                foundDigit = true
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

        guard foundDigit, value > 0 else { return nil }
        return DockBadgeCount(minimum: value, isLowerBound: isLowerBound)
    }

    private func collectBadgeLabels(
        from element: AXUIElement,
        depth: Int,
        into labels: inout [String]
    ) {
        guard depth <= maximumTraversalDepth else { return }

        let role = stringAttribute(kAXRoleAttribute as CFString, of: element)
        let subrole = stringAttribute(kAXSubroleAttribute as CFString, of: element)
        if role == kAXDockItemRole as String,
           subrole == kAXApplicationDockItemSubrole as String,
           let label = stringAttribute(statusLabelAttribute, of: element) {
            labels.append(label)
            return
        }

        for child in elementArrayAttribute(kAXChildrenAttribute as CFString, of: element) {
            collectBadgeLabels(from: child, depth: depth + 1, into: &labels)
        }
    }

    private func stringAttribute(_ attribute: CFString, of element: AXUIElement) -> String? {
        var rawValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &rawValue) == .success,
              let rawValue else { return nil }
        return rawValue as? String
    }

    private func elementArrayAttribute(
        _ attribute: CFString,
        of element: AXUIElement
    ) -> [AXUIElement] {
        var rawValue: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &rawValue) == .success,
              let rawValue else { return [] }
        return rawValue as? [AXUIElement] ?? []
    }
}
