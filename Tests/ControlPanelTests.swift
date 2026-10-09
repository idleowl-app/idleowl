import AppKit

@main
private enum ControlPanelTests {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        precondition(NSScreen.main != nil, "ControlPanelTests require a macOS display session")

        // Position the anchor around the cursor without moving the user's mouse.
        let mouse = NSEvent.mouseLocation
        let anchorWindow = NSWindow(
            contentRect: NSRect(x: mouse.x - 10, y: mouse.y - 10, width: 20, height: 20),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        anchorWindow.isReleasedWhenClosed = false
        let anchor = NSView(frame: NSRect(x: 0, y: 0, width: 20, height: 20))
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

        anchorWindow.setFrameOrigin(NSPoint(x: mouse.x + 1_000, y: mouse.y + 1_000))
        present()
        panel.dismissForOutsideInteraction()
        precondition(!panel.isVisible, "Other outside clicks must still dismiss the panel")
        precondition(closeCount == 2)

        present()
        panel.resignKey()
        precondition(!panel.isVisible, "Losing key focus away from the anchor must dismiss the panel")
        precondition(closeCount == 3)

        anchorWindow.setFrameOrigin(NSPoint(x: mouse.x - 10, y: mouse.y - 10))
        present()
        panel.cancelOperation(nil)
        precondition(!panel.isVisible, "Escape must dismiss even with the cursor over the anchor")
        precondition(closeCount == 4)

        anchorWindow.close()
        print("ControlPanelTests passed")
    }
}
