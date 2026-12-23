import AppKit
import ApplicationServices

final class AccessibilityController {
    var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// From 27.3, macOS shows its prompt only for apps Apple has entitled as assistive technology.
    /// Any other app has to be added by hand in System Settings, so Idleless explains how.
    var needsManualGrant: Bool {
        if #available(macOS 27.3, *) { return true }
        return false
    }

    /// Shows macOS's prompt, where it still has one.
    @discardableResult
    func requestAccess() -> Bool {
        let options = [
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
        ] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// The steps macOS 27.3 and later need, in System Settings' own words.
    func makeInstructionsAlert() -> NSAlert {
        let alert = NSAlert()
        alert.messageText = "Idleless Needs Accessibility Access"
        alert.informativeText = """
            Without it, your Mac stays awake, but apps can still see you as idle. \
            Idleless uses it to post a mouse event that doesn’t move the pointer, and to read the Dock’s badges.

            In System Settings, under Privacy & Security → System & App Protection Override:

            1. Click + and pick Idleless under Recently Requested. If it isn’t there, use Choose App…
            2. Choose Override System Protections, and confirm.
            """
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Not Now")
        return alert
    }

    func openSettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else { return }
        NSWorkspace.shared.open(url)
    }
}

