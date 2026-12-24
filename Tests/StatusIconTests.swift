import AppKit

@main
private enum StatusIconTests {
    static func main() {
        NSApplication.shared.setActivationPolicy(.accessory)
        eyesAreYellowOnlyWhenOn()
        onFollowsTheMenuBar()
        print("StatusIconTests passed")
    }

    // Points in the icon's 18 × 18 canvas, from the top left.
    private static let beak = (9.0, 13.4)
    private static let leftEye = (2.2, 9.6)
    private static let rightEye = (15.8, 9.6)
    private static let pupils = [(4.6, 9.6), (13.4, 9.6)]

    private static func eyesAreYellowOnlyWhenOn() {
        precondition(StatusIcon.off.image().isTemplate, "macOS tints the off icon")
        precondition(!StatusIcon.on.image().isTemplate, "A template would lose its yellow")

        let alert = render(StatusIcon.alert.image(), .aqua)
        for point in [beak, rightEye] {
            let color = alert(point)
            precondition(color.redComponent > 0.9 && color.greenComponent < 0.7, "The alert is orange: \(color)")
        }
    }

    private static func onFollowsTheMenuBar() {
        // One image throughout: the menu bar can change under the icon.
        let icon = StatusIcon.on.image(accessibilityDescription: "Idleowl is on")
        precondition(icon.accessibilityDescription == "Idleowl is on")
        for (appearance, isDark) in [(NSAppearance.Name.aqua, false), (.darkAqua, true), (.aqua, false)] {
            let color = render(icon, appearance)
            let body = color(beak)
            precondition(body.alphaComponent > 0.7)
            precondition(isDark ? body.redComponent > 0.9 : body.redComponent < 0.1, "\(appearance): \(body)")
            for eye in [leftEye, rightEye].map(color) {
                precondition(eye.redComponent > 0.9 && eye.greenComponent > 0.7 && eye.blueComponent < 0.3,
                             "\(appearance): the eyes are yellow, not \(eye)")
            }
            for pupil in pupils.map(color) {
                precondition(pupil.redComponent < 0.2 && pupil.alphaComponent > 0.9, "\(appearance): \(pupil)")
            }
        }
    }

    /// Draws `image` at 4x as a view of that appearance would, and returns the color at a point of it.
    private static func render(_ image: NSImage, _ appearance: NSAppearance.Name) -> ((Double, Double)) -> NSColor {
        let scale = 4.0
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 72, pixelsHigh: 72, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSAppearance(named: appearance)!.performAsCurrentDrawingAppearance {
            image.draw(in: NSRect(x: 0, y: 0, width: 72, height: 72))
        }
        NSGraphicsContext.restoreGraphicsState()
        return { point in bitmap.colorAt(x: Int(point.0 * scale), y: Int(point.1 * scale))! }
    }
}
