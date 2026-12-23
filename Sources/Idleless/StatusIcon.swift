import AppKit

/// The owl in the menu bar. Each case is a black SVG in Resources; macOS tints `off` and `on`.
enum StatusIcon: String {
    /// Both eyes shut.
    case off
    /// Both eyes open.
    case on
    /// One eye open: Idleless is on, but Accessibility access is missing.
    case alert

    func image(accessibilityDescription: String? = nil) -> NSImage {
        let name = "StatusIcon-\(rawValue)"
        guard let url = Bundle.main.url(forResource: name, withExtension: "svg"),
              let image = NSImage(contentsOf: url) else {
            fatalError("\(name).svg is missing from the app bundle")
        }
        image.isTemplate = true
        let icon = self == .alert ? Self.colored(image, .systemOrange) : image
        icon.accessibilityDescription = accessibilityDescription
        return icon
    }

    /// macOS 27 draws a status item's `contentTintColor` as black, so the color goes into the image.
    private static func colored(_ image: NSImage, _ color: NSColor) -> NSImage {
        NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }
}
