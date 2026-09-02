import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private enum MenuLayout {
        static let width: CGFloat = 300
        static let horizontalInset: CGFloat = 14
        static let contentInset: CGFloat = 32
    }

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let powerAssertion = PowerAssertionController()
    private let activity = ActivityController()
    private let accessibility = AccessibilityController()
    private let displayDimming = DisplayDimmingController()
    private let badgeOverlay = BadgeOverlayController()

    private var isEnabled = false
    private var hasExplainedAccessibility = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        logLaunch()
        NSApp.setActivationPolicy(.accessory)
        configureStatusItem()
        activity.startObservingUserActivity()

        activity.accessibilityChanged = { [weak self] _ in
            self?.updateStatusItem()
        }
        activity.idleTimeChanged = { [weak self] idleSeconds in
            self?.displayDimming.evaluate(idleSeconds: idleSeconds)
        }
        activity.userDidInteract = { [weak self] in
            self?.displayDimming.userDidInteract()
        }
        displayDimming.dimmedStateChanged = { [weak self] isDimmed in
            if isDimmed {
                self?.badgeOverlay.start()
            } else {
                self?.badgeOverlay.stop()
            }
        }
        updateStatusItem()
    }

    func applicationWillTerminate(_ notification: Notification) {
        disable()
        activity.stopObservingUserActivity()
        AppLog.log(.app, "ZZZ terminated")
        AppLog.shared.flush()
    }

    private func logLaunch() {
        let bundle = Bundle.main
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        let process = ProcessInfo.processInfo
        AppLog.log(.app, "ZZZ \(version) (\(build)) launched as pid \(process.processIdentifier) "
            + "on macOS \(process.operatingSystemVersionString); "
            + "log file: \(AppLog.shared.fileURL.path)")
        AppLog.log(.settings, "Startup settings: \(displayDimming.settingsSummary); "
            + "Launch at Login: \(Self.describe(loginItemStatus: SMAppService.mainApp.status))")
        AppLog.log(.accessibility, "Accessibility access \(accessibility.isTrusted ? "granted" : "not granted") at launch")
    }

    private static func describe(loginItemStatus status: SMAppService.Status) -> String {
        switch status {
        case .enabled: return "enabled"
        case .requiresApproval: return "requires approval"
        case .notFound: return "not found"
        case .notRegistered: return "not registered"
        @unknown default: return "unknown"
        }
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }
        menu.minimumWidth = MenuLayout.width
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.imagePosition = .imageOnly
        button.setAccessibilityLabel("ZZZ")
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        displayDimming.userDidInteract()
        activity.noteUserActivity()

        if NSApp.currentEvent?.type == .rightMouseUp {
            AppLog.log(.app, "Menu-bar icon right-clicked; showing menu")
            presentMenu()
        } else {
            AppLog.log(.app, "Menu-bar icon left-clicked; toggling ZZZ")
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
            AppLog.log(.app, "ZZZ could not turn on: \(error.localizedDescription)")
            presentError(title: "ZZZ Could Not Start", message: error.localizedDescription)
            return
        }

        isEnabled = true
        AppLog.log(.app, "ZZZ turned on (\(displayDimming.settingsSummary))")
        displayDimming.setNoSleepActive(true)
        activity.start()
        updateStatusItem()

        guard !accessibility.isTrusted else { return }
        AppLog.log(.accessibility, "Accessibility access missing; prompting the user")
        accessibility.requestAccess()
        updateStatusItem()

        if !hasExplainedAccessibility {
            hasExplainedAccessibility = true
            presentAccessibilityExplanation()
        }
    }

    private func disable() {
        displayDimming.setNoSleepActive(false)
        guard isEnabled || powerAssertion.isActive else { return }
        activity.stop()
        powerAssertion.disable()
        isEnabled = false
        AppLog.log(.app, "ZZZ turned off")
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

        addMenuHeader()

        if isEnabled && !accessibility.isTrusted {
            let accessItem = NSMenuItem(
                title: "Accessibility Access Needed…",
                action: #selector(openAccessibilitySettings),
                keyEquivalent: ""
            )
            accessItem.target = self
            accessItem.image = menuImage(named: "exclamationmark.triangle.fill")
            accessItem.toolTip = "Open Privacy & Security settings"
            menu.addItem(accessItem)
        } else {
            let statusTitle = isEnabled ? "Active — Mac Will Stay Awake" : "Inactive"
            let status = NSMenuItem(title: statusTitle, action: nil, keyEquivalent: "")
            status.image = menuImage(named: isEnabled ? "checkmark.circle.fill" : "moon.zzz")
            status.isEnabled = false
            menu.addItem(status)
        }

        menu.addItem(.separator())
        addSectionHeader("Display Dimming")
        addDisplayDimmingMenuEntries()
        menu.addItem(.separator())
        addSectionHeader("General")
        addLoginItemMenuEntry()
        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit ZZZ", action: #selector(quitApplication), keyEquivalent: "q")
        quit.target = self
        quit.image = menuImage(named: "power")
        menu.addItem(quit)
    }

    private func addMenuHeader() {
        let item = NSMenuItem()
        let header = NSView(frame: NSRect(x: 0, y: 0, width: MenuLayout.width, height: 48))

        let title = NSTextField(labelWithString: "ZZZ")
        title.font = .systemFont(ofSize: 18, weight: .semibold)
        title.textColor = .labelColor
        title.frame = NSRect(
            x: MenuLayout.horizontalInset,
            y: 13,
            width: 190,
            height: 24
        )

        let enabledSwitch = NSSwitch()
        enabledSwitch.controlSize = .regular
        enabledSwitch.state = isEnabled ? .on : .off
        enabledSwitch.target = self
        enabledSwitch.action = #selector(toggleFromMenu(_:))
        enabledSwitch.sizeToFit()
        enabledSwitch.frame.origin = NSPoint(
            x: MenuLayout.width - MenuLayout.horizontalInset - enabledSwitch.frame.width,
            y: (header.frame.height - enabledSwitch.frame.height) / 2
        )
        enabledSwitch.setAccessibilityLabel("Enable ZZZ")

        header.addSubview(title)
        header.addSubview(enabledSwitch)
        item.view = header
        menu.addItem(item)
    }

    private func addSectionHeader(_ text: String) {
        let item = NSMenuItem()
        let container = NSView(frame: NSRect(x: 0, y: 0, width: MenuLayout.width, height: 29))
        let label = NSTextField(labelWithString: text)
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = .secondaryLabelColor
        label.frame = NSRect(
            x: MenuLayout.horizontalInset,
            y: 4,
            width: MenuLayout.width - (MenuLayout.horizontalInset * 2),
            height: 18
        )
        container.addSubview(label)
        item.view = container
        menu.addItem(item)
    }

    private func addSwitchRow(
        title: String,
        subtitle: String? = nil,
        state: NSControl.StateValue,
        action: Selector
    ) {
        let rowHeight: CGFloat = subtitle == nil ? 38 : 48
        let item = NSMenuItem()
        let row = NSView(frame: NSRect(x: 0, y: 0, width: MenuLayout.width, height: rowHeight))

        let toggle = NSSwitch()
        toggle.controlSize = .regular
        toggle.state = state
        toggle.target = self
        toggle.action = action
        toggle.sizeToFit()
        toggle.frame.origin = NSPoint(
            x: MenuLayout.width - MenuLayout.horizontalInset - toggle.frame.width,
            y: (rowHeight - toggle.frame.height) / 2
        )
        toggle.setAccessibilityLabel(title)

        let textWidth = toggle.frame.minX - MenuLayout.horizontalInset - 12
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 14)
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail
        label.frame = NSRect(
            x: MenuLayout.horizontalInset,
            y: subtitle == nil ? 10 : 23,
            width: textWidth,
            height: 18
        )

        row.addSubview(label)
        row.addSubview(toggle)

        if let subtitle {
            let detail = NSTextField(labelWithString: subtitle)
            detail.font = .systemFont(ofSize: 11)
            detail.textColor = .secondaryLabelColor
            detail.lineBreakMode = .byTruncatingTail
            detail.frame = NSRect(
                x: MenuLayout.horizontalInset,
                y: 7,
                width: textWidth,
                height: 14
            )
            row.addSubview(detail)
        }

        item.view = row
        menu.addItem(item)
    }

    private func menuImage(named symbolName: String) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        let image = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: nil
        )?.withSymbolConfiguration(configuration)
        image?.isTemplate = true
        return image
    }

    private func addDisplayDimmingMenuEntries() {
        addSwitchRow(
            title: "Enable Display Dimming",
            state: displayDimming.isEnabled ? .on : .off,
            action: #selector(setDisplayDimmingFromMenu(_:))
        )

        let screenSaverValue = formattedDelay(displayDimming.screenSaverDelaySeconds)
        addSwitchRow(
            title: "Sync with Screen Saver",
            subtitle: "Current delay: \(screenSaverValue)",
            state: displayDimming.syncWithScreenSaver ? .on : .off,
            action: #selector(setScreenSaverSyncFromMenu(_:))
        )

        let delayItem = NSMenuItem(title: "Dim After", action: nil, keyEquivalent: "")
        delayItem.image = menuImage(named: "timer")
        let delayMenu = NSMenu(title: "Dim After")
        for minutes in DisplayDimmingController.availableDelayMinutes {
            let item = NSMenuItem(
                title: minutes == 1 ? "1 Minute" : "\(minutes) Minutes",
                action: #selector(selectDimmingDelay(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.tag = minutes
            item.state = displayDimming.delayMinutes == minutes ? .on : .off
            delayMenu.addItem(item)
        }
        delayItem.submenu = delayMenu
        delayItem.isEnabled = !displayDimming.syncWithScreenSaver
        menu.addItem(delayItem)

        let brightnessItem = NSMenuItem()
        let brightnessView = NSView(frame: NSRect(x: 0, y: 0, width: MenuLayout.width, height: 52))
        let percentage = Int((displayDimming.dimBrightness * 100).rounded())
        let label = NSTextField(labelWithString: "Dim Brightness: \(percentage)%")
        label.frame = NSRect(
            x: MenuLayout.contentInset,
            y: 30,
            width: MenuLayout.width - MenuLayout.contentInset - MenuLayout.horizontalInset,
            height: 17
        )
        label.tag = 1

        let slider = NSSlider(
            value: displayDimming.dimBrightness * 100,
            minValue: 1,
            maxValue: 100,
            target: self,
            action: #selector(changeDimBrightness(_:))
        )
        slider.frame = NSRect(
            x: MenuLayout.contentInset,
            y: 5,
            width: MenuLayout.width - MenuLayout.contentInset - MenuLayout.horizontalInset,
            height: 20
        )
        slider.isContinuous = true
        brightnessView.addSubview(label)
        brightnessView.addSubview(slider)
        brightnessItem.view = brightnessView
        menu.addItem(brightnessItem)

        let previewItem = NSMenuItem(
            title: "Preview Dimming",
            action: #selector(previewDimming),
            keyEquivalent: ""
        )
        previewItem.target = self
        previewItem.image = menuImage(named: "play.fill")
        menu.addItem(previewItem)
    }

    private func formattedDelay(_ seconds: TimeInterval?) -> String {
        guard let seconds else { return "Off" }
        let minutes = Int((seconds / 60).rounded())
        if minutes < 1 { return "<1 min" }
        return minutes == 1 ? "1 min" : "\(minutes) min"
    }

    @objc private func setDisplayDimmingFromMenu(_ sender: NSSwitch) {
        displayDimming.isEnabled = sender.state == .on
        menu.cancelTracking()
    }

    @objc private func toggleFromMenu(_ sender: NSSwitch) {
        menu.cancelTracking()
        if sender.state == .on && !isEnabled {
            enable()
        } else if sender.state == .off && isEnabled {
            disable()
        }
    }

    @objc private func setScreenSaverSyncFromMenu(_ sender: NSSwitch) {
        displayDimming.syncWithScreenSaver = sender.state == .on
        menu.cancelTracking()
    }

    @objc private func selectDimmingDelay(_ sender: NSMenuItem) {
        displayDimming.delayMinutes = sender.tag
    }

    @objc private func changeDimBrightness(_ sender: NSSlider) {
        displayDimming.dimBrightness = sender.doubleValue / 100
        if let label = sender.superview?.viewWithTag(1) as? NSTextField {
            label.stringValue = "Dim Brightness: \(Int(sender.doubleValue.rounded()))%"
        }
        // The slider is continuous; log only the value the drag settles on.
        if NSApp.currentEvent?.type != .leftMouseDragged {
            AppLog.log(.settings, "Dim brightness set to \(Int(sender.doubleValue.rounded()))%")
        }
    }

    @objc private func previewDimming() {
        AppLog.log(.app, "Preview Dimming chosen from menu")
        activity.noteUserActivity()
        displayDimming.preview { [weak self] in
            self?.presentError(
                title: "Display Dimming Unavailable",
                message: "ZZZ could not control the brightness of any connected display. Some external displays do not expose brightness control to macOS."
            )
        }
    }

    private func addLoginItemMenuEntry() {
        let service = SMAppService.mainApp
        addSwitchRow(
            title: "Launch at Login",
            subtitle: loginItemSubtitle(for: service.status),
            state: service.status == .enabled ? .on : .off,
            action: #selector(setLaunchAtLoginFromMenu(_:))
        )
    }

    private func loginItemSubtitle(for status: SMAppService.Status) -> String? {
        switch status {
        case .requiresApproval:
            return "Approval required in System Settings"
        case .notFound:
            return "App is not installed"
        default:
            return nil
        }
    }

    @objc private func setLaunchAtLoginFromMenu(_ sender: NSSwitch) {
        menu.cancelTracking()
        toggleLaunchAtLogin()
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp

        do {
            switch service.status {
            case .enabled:
                try service.unregister()
                AppLog.log(.loginItem, "Launch at Login disabled")
            case .requiresApproval:
                AppLog.log(.loginItem, "Launch at Login requires approval; opening Login Items settings")
                SMAppService.openSystemSettingsLoginItems()
            default:
                try service.register()
                AppLog.log(.loginItem, "Launch at Login registered; status: \(Self.describe(loginItemStatus: service.status))")
                if service.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            }
        } catch {
            AppLog.log(.loginItem, "Launch at Login change failed: \(error.localizedDescription)")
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
        AppLog.log(.app, "Quit chosen from menu")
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
