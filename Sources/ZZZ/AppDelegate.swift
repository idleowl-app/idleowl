import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Live controls inside the panel so state changes can be reflected without rebuilding it.
    private struct PanelControls {
        let enabledSwitch: NSSwitch
        let statusRow: PanelRowButton
        let dimmingSwitch: NSSwitch
        let syncSwitch: NSSwitch
        let syncSubtitle: NSTextField
        let delayPopUp: NSPopUpButton
        let brightnessValue: NSTextField
        let brightnessSlider: NSSlider
        let loginSwitch: NSSwitch
        let loginSubtitle: String?
    }

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let panel = ControlPanel()
    private var panelControls: PanelControls?
    private let powerAssertion = PowerAssertionController()
    private let activity = ActivityController()
    private let accessibility = AccessibilityController()
    private let displayDimming = DisplayDimmingController()
    private let badgeOverlay = BadgeOverlayController()

    private var isEnabled = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        logLaunch()
        NSApp.setActivationPolicy(.accessory)
        configureStatusItem()
        activity.startObservingUserActivity()
        observeWakeForSpacesWorkaround()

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
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        disable()
        activity.stopObservingUserActivity()
        AppLog.log(.app, "ZZZ terminated")
        AppLog.shared.flush()
    }

    private func observeWakeForSpacesWorkaround() {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        guard version.majorVersion == 27,
              version.minorVersion == 0,
              version.patchVersion == 0 else { return }

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(restartDockAfterWake(_:)),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        AppLog.log(.power, "macOS 27.0 Spaces shortcut workaround enabled")
    }

    @objc private func restartDockAfterWake(_ notification: Notification) {
        // macOS 27.0 can lose Spaces keyboard shortcuts after system sleep.
        // Restart Dock once for each system wake; display wakes do not trigger this.
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        process.arguments = ["Dock"]
        process.terminationHandler = { process in
            DispatchQueue.main.async {
                AppLog.log(.power, "Wake workaround: killall Dock exited with status \(process.terminationStatus)")
            }
        }

        do {
            try process.run()
            AppLog.log(.power, "System woke; running killall Dock to restore Spaces keyboard shortcuts")
        } catch {
            AppLog.log(.power, "Wake workaround could not run killall Dock: \(error.localizedDescription)")
        }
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
        panel.onClose = { [weak self] in
            self?.statusItem.button?.isHighlighted = false
            self?.panelControls = nil
        }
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
            if panel.isVisible {
                panel.close()
            } else {
                AppLog.log(.app, "Menu-bar icon right-clicked; showing panel")
                presentPanel()
            }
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
        refreshPanel()
    }

    // MARK: - Panel

    private func presentPanel() {
        guard let button = statusItem.button else { return }
        panel.present(buildPanelContent(), below: button)
        button.isHighlighted = true
    }

    private func rebuildPanel() {
        guard panel.isVisible else { return }
        panel.replaceContent(buildPanelContent())
    }

    /// Updates control values in place; rebuilds only when the row structure changed.
    private func refreshPanel() {
        guard panel.isVisible, let controls = panelControls else { return }
        if loginItemSubtitle(for: SMAppService.mainApp.status) != controls.loginSubtitle {
            rebuildPanel()
            return
        }

        setSwitch(controls.enabledSwitch, on: isEnabled)
        configureStatusRow(controls.statusRow)
        setSwitch(controls.dimmingSwitch, on: displayDimming.isEnabled)
        setSwitch(controls.syncSwitch, on: displayDimming.syncWithScreenSaver)
        controls.syncSubtitle.stringValue = "Current delay: \(formattedDelay(displayDimming.screenSaverDelaySeconds))"
        controls.delayPopUp.selectItem(withTag: displayDimming.delayMinutes)
        controls.delayPopUp.isEnabled = !displayDimming.syncWithScreenSaver
        controls.brightnessSlider.doubleValue = displayDimming.dimBrightness * 100
        controls.brightnessValue.stringValue = brightnessText(displayDimming.dimBrightness * 100)
        setSwitch(controls.loginSwitch, on: SMAppService.mainApp.status == .enabled)
    }

    private func setSwitch(_ control: NSSwitch, on: Bool) {
        let state: NSControl.StateValue = on ? .on : .off
        if control.state != state {
            control.state = state
        }
    }

    private func buildPanelContent() -> NSView {
        let builder = PanelContentBuilder()

        let (header, enabledSwitch) = makeHeader()
        builder.add(header)

        let statusRow = PanelRowButton(title: "", symbolName: nil)
        configureStatusRow(statusRow)
        builder.add(statusRow)

        builder.addSeparator()
        builder.addSectionHeader("Display Dimming")

        let dimming = makeSwitchRow(
            title: "Enable Display Dimming",
            state: displayDimming.isEnabled ? .on : .off,
            action: #selector(setDisplayDimmingFromPanel(_:))
        )
        builder.add(dimming.row)

        let sync = makeSwitchRow(
            title: "Sync with Screen Saver",
            subtitle: "Current delay: \(formattedDelay(displayDimming.screenSaverDelaySeconds))",
            state: displayDimming.syncWithScreenSaver ? .on : .off,
            action: #selector(setScreenSaverSyncFromPanel(_:))
        )
        builder.add(sync.row)

        let (delayRow, delayPopUp) = makeDelayRow()
        builder.add(delayRow)

        let (brightnessRow, brightnessValue, brightnessSlider) = makeBrightnessRow()
        builder.add(brightnessRow)

        builder.add(PanelRowButton(
            title: "Preview Dimming",
            symbolName: "play.fill",
            target: self,
            action: #selector(previewDimming)
        ))

        builder.addSeparator()
        builder.addSectionHeader("General")

        let loginStatus = SMAppService.mainApp.status
        let loginSubtitle = loginItemSubtitle(for: loginStatus)
        let login = makeSwitchRow(
            title: "Launch at Login",
            subtitle: loginSubtitle,
            state: loginStatus == .enabled ? .on : .off,
            action: #selector(setLaunchAtLoginFromPanel(_:))
        )
        builder.add(login.row)

        builder.addSeparator()
        builder.add(PanelRowButton(
            title: "Quit ZZZ",
            symbolName: "power",
            target: self,
            action: #selector(quitApplication)
        ))

        panelControls = PanelControls(
            enabledSwitch: enabledSwitch,
            statusRow: statusRow,
            dimmingSwitch: dimming.toggle,
            syncSwitch: sync.toggle,
            syncSubtitle: sync.subtitle!,
            delayPopUp: delayPopUp,
            brightnessValue: brightnessValue,
            brightnessSlider: brightnessSlider,
            loginSwitch: login.toggle,
            loginSubtitle: loginSubtitle
        )
        return builder.build()
    }

    private func configureStatusRow(_ row: PanelRowButton) {
        if isEnabled && !accessibility.isTrusted {
            row.title = "Accessibility Access Needed…"
            row.symbolName = "exclamationmark.triangle.fill"
            row.toolTip = "Open Privacy & Security settings"
            row.isInteractive = true
            row.target = self
            row.action = #selector(openAccessibilitySettings)
        } else {
            row.title = isEnabled ? "Active — Mac Will Stay Awake" : "Inactive"
            row.symbolName = isEnabled ? "checkmark.circle.fill" : "moon.zzz"
            row.toolTip = nil
            row.isInteractive = false
            row.target = nil
            row.action = nil
        }
    }

    private func makeHeader() -> (NSView, NSSwitch) {
        let header = NSView(frame: NSRect(x: 0, y: 0, width: PanelLayout.width, height: 48))

        let title = NSTextField(labelWithString: "ZZZ")
        title.font = .systemFont(ofSize: 18, weight: .semibold)
        title.textColor = .labelColor
        title.frame = NSRect(
            x: PanelLayout.horizontalInset,
            y: 13,
            width: 190,
            height: 24
        )

        let enabledSwitch = NSSwitch()
        enabledSwitch.controlSize = .regular
        enabledSwitch.state = isEnabled ? .on : .off
        enabledSwitch.target = self
        enabledSwitch.action = #selector(toggleFromPanel(_:))
        enabledSwitch.sizeToFit()
        enabledSwitch.frame.origin = NSPoint(
            x: PanelLayout.width - PanelLayout.horizontalInset - enabledSwitch.frame.width,
            y: (header.frame.height - enabledSwitch.frame.height) / 2
        )
        enabledSwitch.setAccessibilityLabel("Enable ZZZ")

        header.addSubview(title)
        header.addSubview(enabledSwitch)
        return (header, enabledSwitch)
    }

    private func makeSwitchRow(
        title: String,
        subtitle: String? = nil,
        state: NSControl.StateValue,
        action: Selector
    ) -> (row: NSView, toggle: NSSwitch, subtitle: NSTextField?) {
        let rowHeight: CGFloat = subtitle == nil ? 38 : 48
        let row = NSView(frame: NSRect(x: 0, y: 0, width: PanelLayout.width, height: rowHeight))

        let toggle = NSSwitch()
        toggle.controlSize = .regular
        toggle.state = state
        toggle.target = self
        toggle.action = action
        toggle.sizeToFit()
        toggle.frame.origin = NSPoint(
            x: PanelLayout.width - PanelLayout.horizontalInset - toggle.frame.width,
            y: (rowHeight - toggle.frame.height) / 2
        )
        toggle.setAccessibilityLabel(title)

        let textWidth = toggle.frame.minX - PanelLayout.horizontalInset - 12
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 14)
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail
        label.frame = NSRect(
            x: PanelLayout.horizontalInset,
            y: subtitle == nil ? 10 : 23,
            width: textWidth,
            height: 18
        )

        row.addSubview(label)
        row.addSubview(toggle)

        var detail: NSTextField?
        if let subtitle {
            let field = NSTextField(labelWithString: subtitle)
            field.font = .systemFont(ofSize: 11)
            field.textColor = .secondaryLabelColor
            field.lineBreakMode = .byTruncatingTail
            field.frame = NSRect(
                x: PanelLayout.horizontalInset,
                y: 7,
                width: textWidth,
                height: 14
            )
            row.addSubview(field)
            detail = field
        }

        return (row, toggle, detail)
    }

    private func makeDelayRow() -> (NSView, NSPopUpButton) {
        let rowHeight: CGFloat = 38
        let row = NSView(frame: NSRect(x: 0, y: 0, width: PanelLayout.width, height: rowHeight))

        let popUp = NSPopUpButton(frame: .zero, pullsDown: false)
        popUp.target = self
        popUp.action = #selector(selectDimmingDelay(_:))
        for minutes in DisplayDimmingController.availableDelayMinutes {
            popUp.addItem(withTitle: minutes == 1 ? "1 Minute" : "\(minutes) Minutes")
            popUp.lastItem?.tag = minutes
        }
        popUp.selectItem(withTag: displayDimming.delayMinutes)
        popUp.isEnabled = !displayDimming.syncWithScreenSaver
        popUp.sizeToFit()
        popUp.frame.origin = NSPoint(
            x: PanelLayout.width - PanelLayout.horizontalInset - popUp.frame.width,
            y: (rowHeight - popUp.frame.height) / 2
        )
        popUp.setAccessibilityLabel("Dim After")

        let label = NSTextField(labelWithString: "Dim After")
        label.font = .systemFont(ofSize: 14)
        label.textColor = .labelColor
        label.frame = NSRect(
            x: PanelLayout.horizontalInset,
            y: 10,
            width: popUp.frame.minX - PanelLayout.horizontalInset - 12,
            height: 18
        )

        row.addSubview(label)
        row.addSubview(popUp)
        return (row, popUp)
    }

    private func makeBrightnessRow() -> (NSView, NSTextField, NSSlider) {
        let row = NSView(frame: NSRect(x: 0, y: 0, width: PanelLayout.width, height: 58))
        let contentWidth = PanelLayout.width - PanelLayout.horizontalInset * 2

        let label = NSTextField(labelWithString: "Dim Brightness")
        label.font = .systemFont(ofSize: 14)
        label.textColor = .labelColor
        label.frame = NSRect(x: PanelLayout.horizontalInset, y: 34, width: contentWidth - 60, height: 18)

        let value = NSTextField(labelWithString: brightnessText(displayDimming.dimBrightness * 100))
        value.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        value.textColor = .secondaryLabelColor
        value.alignment = .right
        value.frame = NSRect(x: PanelLayout.width - PanelLayout.horizontalInset - 60, y: 35, width: 60, height: 17)

        let iconSize: CGFloat = 18
        let iconY: CGFloat = 8
        let lowIcon = makeSymbolImageView("sun.min", pointSize: 12)
        lowIcon.frame = NSRect(x: PanelLayout.horizontalInset, y: iconY, width: iconSize, height: iconSize)
        let highIcon = makeSymbolImageView("sun.max", pointSize: 14)
        highIcon.frame = NSRect(
            x: PanelLayout.width - PanelLayout.horizontalInset - iconSize,
            y: iconY,
            width: iconSize,
            height: iconSize
        )

        let slider = NSSlider(
            value: displayDimming.dimBrightness * 100,
            minValue: 1,
            maxValue: 100,
            target: self,
            action: #selector(changeDimBrightness(_:))
        )
        slider.isContinuous = true
        slider.frame = NSRect(
            x: lowIcon.frame.maxX + 6,
            y: iconY - 1,
            width: highIcon.frame.minX - 6 - (lowIcon.frame.maxX + 6),
            height: 20
        )
        slider.setAccessibilityLabel("Dim Brightness")

        row.addSubview(label)
        row.addSubview(value)
        row.addSubview(lowIcon)
        row.addSubview(highIcon)
        row.addSubview(slider)
        return (row, value, slider)
    }

    private func makeSymbolImageView(_ symbolName: String, pointSize: CGFloat) -> NSImageView {
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        image?.isTemplate = true
        let view = NSImageView(image: image ?? NSImage())
        view.imageScaling = .scaleProportionallyDown
        view.contentTintColor = .secondaryLabelColor
        return view
    }

    private func brightnessText(_ percent: Double) -> String {
        "\(Int(percent.rounded()))%"
    }

    private func formattedDelay(_ seconds: TimeInterval?) -> String {
        guard let seconds else { return "Off" }
        let minutes = Int((seconds / 60).rounded())
        if minutes < 1 { return "<1 min" }
        return minutes == 1 ? "1 min" : "\(minutes) min"
    }

    @objc private func setDisplayDimmingFromPanel(_ sender: NSSwitch) {
        displayDimming.isEnabled = sender.state == .on
        refreshPanel()
    }

    @objc private func toggleFromPanel(_ sender: NSSwitch) {
        if sender.state == .on && !isEnabled {
            enable()
        } else if sender.state == .off && isEnabled {
            disable()
        }
        refreshPanel()
    }

    @objc private func setScreenSaverSyncFromPanel(_ sender: NSSwitch) {
        displayDimming.syncWithScreenSaver = sender.state == .on
        refreshPanel()
    }

    @objc private func selectDimmingDelay(_ sender: NSPopUpButton) {
        displayDimming.delayMinutes = sender.selectedTag()
    }

    @objc private func changeDimBrightness(_ sender: NSSlider) {
        displayDimming.dimBrightness = sender.doubleValue / 100
        panelControls?.brightnessValue.stringValue = brightnessText(sender.doubleValue)
        // The slider is continuous; log only the value the drag settles on.
        if NSApp.currentEvent?.type != .leftMouseDragged {
            AppLog.log(.settings, "Dim brightness set to \(Int(sender.doubleValue.rounded()))%")
        }
    }

    @objc private func previewDimming() {
        AppLog.log(.app, "Preview Dimming chosen from panel")
        panel.close()
        activity.noteUserActivity()
        displayDimming.preview { [weak self] in
            self?.presentError(
                title: "Display Dimming Unavailable",
                message: "ZZZ could not control the brightness of any connected display. Some external displays do not expose brightness control to macOS."
            )
        }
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

    @objc private func setLaunchAtLoginFromPanel(_ sender: NSSwitch) {
        toggleLaunchAtLogin()
        refreshPanel()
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
        panel.close()
        accessibility.openSettings()
    }

    @objc private func quitApplication() {
        AppLog.log(.app, "Quit chosen from panel")
        panel.close()
        disable()
        NSApp.terminate(nil)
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
