import AppKit

@main
private enum ControlPanelTests {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        precondition(NSScreen.main != nil, "ControlPanelTests require a macOS display session")

        // The anchor covers every screen, so the cursor is over it even if the user moves the mouse,
        // or is moved clear of them all. Its window stays hidden, and the panels open below the screens.
        let overCursor = NSScreen.screens.reduce(NSRect.null) { $0.union($1.frame) }.insetBy(dx: -100, dy: -100)
        let awayFromCursor = overCursor.offsetBy(dx: overCursor.width, dy: 0)
        let anchorWindow = NSWindow(
            contentRect: overCursor,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        anchorWindow.isReleasedWhenClosed = false
        let anchor = NSView(frame: NSRect(origin: .zero, size: overCursor.size))
        anchorWindow.contentView = anchor

        let panel = ControlPanel()
        var closeCount = 0
        panel.onClose = { closeCount += 1 }

        func present() {
            panel.present(NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 100)), below: anchor)
            precondition(panel.isVisible)
        }

        present()
        // Both notifications can precede the status-item action for one click.
        panel.dismissForOutsideInteraction()
        panel.resignKey()
        precondition(panel.isVisible, "Anchor clicks must reach the action with the panel still visible")
        precondition(closeCount == 0)
        // The status-item action then closes the panel exactly once.
        panel.close()
        precondition(!panel.isVisible)
        precondition(closeCount == 1)

        anchorWindow.setFrameOrigin(awayFromCursor.origin)
        present()
        panel.dismissForOutsideInteraction()
        precondition(!panel.isVisible, "Other outside clicks must still dismiss the panel")
        precondition(closeCount == 2)

        present()
        panel.resignKey()
        precondition(!panel.isVisible, "Losing key focus away from the anchor must dismiss the panel")
        precondition(closeCount == 3)

        anchorWindow.setFrameOrigin(overCursor.origin)
        present()
        panel.cancelOperation(nil)
        precondition(!panel.isVisible, "Escape must dismiss even with the cursor over the anchor")
        precondition(closeCount == 4)

        anchorWindow.close()
        print("ControlPanelTests passed")
    }
}
