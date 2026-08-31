import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let powerAssertion = PowerAssertionController()
    private let activity = ActivityController()
    private let accessibility = AccessibilityController()

    private var isEnabled = false
    private var hasExplainedAccessibility = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        configureStatusItem()

        activity.accessibilityChanged = { [weak self] _ in
            self?.updateStatusItem()
        }
        updateStatusItem()
    }

    func applicationWillTerminate(_ notification: Notification) {
        disable()
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.imagePosition = .imageOnly
        button.setAccessibilityLabel("ZZZ")
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp {
            presentMenu()
        } else {
            toggle()
        }
    }

    private func toggle() {
        if isEnabled {
            disable()
        } else {
            enable()
        }
    }

    private func enable() {
        do {
            try powerAssertion.enable()
        } catch {
            presentError(title: "ZZZ Could Not Start", message: error.localizedDescription)
            return
        }

        isEnabled = true
        activity.start()
        updateStatusItem()

        guard !accessibility.isTrusted else { return }
        accessibility.requestAccess()
        updateStatusItem()

        if !hasExplainedAccessibility {
            hasExplainedAccessibility = true
            presentAccessibilityExplanation()
        }
    }

    private func disable() {
        guard isEnabled || powerAssertion.isActive else { return }
        activity.stop()
        powerAssertion.disable()
        isEnabled = false
        updateStatusItem()
    }

    private func updateStatusItem() {
        guard let button = statusItem.button else { return }

        let symbolName = isEnabled ? "eye.fill" : "moon.zzz"
        let description = isEnabled ? "ZZZ is on" : "ZZZ is off"
        button.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: description)
        button.image?.isTemplate = true

        if isEnabled && !accessibility.isTrusted {
            button.toolTip = "ZZZ: On — Accessibility access needed"
            button.contentTintColor = .systemOrange
        } else if isEnabled {
            button.toolTip = "ZZZ: On"
            button.contentTintColor = nil
        } else {
            button.toolTip = "ZZZ: Off"
            button.contentTintColor = nil
        }

        button.setAccessibilityLabel(description)
        button.setAccessibilityValue(
            isEnabled && !accessibility.isTrusted ? "Accessibility access needed" : nil
        )
    }

    private func presentMenu() {
        rebuildMenu()
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    private func rebuildMenu() {
        menu.removeAllItems()

        let statusTitle: String
        if !isEnabled {
            statusTitle = "Status: Off"
        } else if accessibility.isTrusted {
            statusTitle = "Status: On"
        } else {
            statusTitle = "Status: On — Accessibility Needed"
        }
        let status = NSMenuItem(title: statusTitle, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)

        if isEnabled && !accessibility.isTrusted {
            let accessItem = NSMenuItem(
                title: "Open Accessibility Settings…",
                action: #selector(openAccessibilitySettings),
                keyEquivalent: ""
            )
            accessItem.target = self
            menu.addItem(accessItem)
        }

        menu.addItem(.separator())
        addLoginItemMenuEntry()
        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit ZZZ", action: #selector(quitApplication), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    private func addLoginItemMenuEntry() {
        let service = SMAppService.mainApp
        let item = NSMenuItem(
            title: loginItemTitle(for: service.status),
            action: #selector(toggleLaunchAtLogin),
            keyEquivalent: ""
        )
        item.target = self

        switch service.status {
        case .enabled:
            item.state = .on
        case .requiresApproval:
            item.state = .mixed
        default:
            item.state = .off
        }

        menu.addItem(item)
    }

    private func loginItemTitle(for status: SMAppService.Status) -> String {
        switch status {
        case .requiresApproval:
            return "Launch at Login — Approval Required"
        case .notFound:
            return "Launch at Login — App Not Installed"
        default:
            return "Launch at Login"
        }
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp

        do {
            switch service.status {
            case .enabled:
                try service.unregister()
            case .requiresApproval:
                SMAppService.openSystemSettingsLoginItems()
            default:
                try service.register()
                if service.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            }
        } catch {
            presentError(
                title: "Could Not Change Launch at Login",
                message: error.localizedDescription
            )
        }
    }

    @objc private func openAccessibilitySettings() {
        accessibility.openSettings()
    }

    @objc private func quitApplication() {
        disable()
        NSApp.terminate(nil)
    }

    private func presentAccessibilityExplanation() {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Accessibility Access Needed"
        alert.informativeText = "ZZZ is keeping the display awake, but it cannot keep the Mac from appearing idle until ZZZ is allowed to control this Mac. Enable ZZZ in Privacy & Security → Accessibility."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Later")
        NSApp.activate(ignoringOtherApps: true)

        if alert.runModal() == .alertFirstButtonReturn {
            accessibility.openSettings()
        }
    }

    private func presentError(title: String, message: String) {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
