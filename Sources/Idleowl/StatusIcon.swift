import AppKit

/// The owl in the menu bar. Each case is a black SVG in Resources, and `on` has a second one with its eyes.
enum StatusIcon: String {
    /// Both eyes shut.
    case off
    /// Both eyes open, and yellow.
    case on
    /// One eye open: Idleowl is on, but Accessibility access is missing.
    case alert

    func image(accessibilityDescription: String? = nil) -> NSImage {
        let image = Self.resource("StatusIcon-\(rawValue)")
        let icon: NSImage
        switch self {
        case .off:
            image.isTemplate = true
            icon = image
        case .on:
            // macOS tints all of a template image, the eyes too. `labelColor` follows the menu bar instead.
            icon = Self.colored(image, .labelColor, below: Self.resource("StatusIcon-on-eyes"))
        case .alert:
            icon = Self.colored(image, .systemOrange)
        }
        icon.accessibilityDescription = accessibilityDescription
        return icon
    }

    private static func resource(_ name: String) -> NSImage {
        guard let url = Bundle.main.url(forResource: name, withExtension: "svg"),
              let image = NSImage(contentsOf: url) else {
            fatalError("\(name).svg is missing from the app bundle")
        }
        return image
    }

    /// `image` in one color, with `overlay` on top in its own.
    /// macOS 27 draws a status item's `contentTintColor` as black, so the color goes into the image.
    private static func colored(_ image: NSImage, _ color: NSColor, below overlay: NSImage? = nil) -> NSImage {
        NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect)
            color.set()
            rect.fill(using: .sourceIn)
            overlay?.draw(in: rect)
            return true
        }
    }
}
