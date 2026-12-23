import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let panel = ControlPanel()
    /// The panel's rows, while it's open.
    private var panelContent: PanelContent?
    private let powerAssertion = PowerAssertionController()
    private let activity = ActivityController()
    private let accessibility = AccessibilityController()
    private let displayDimming: DisplayDimmingController
    private let badgeOverlay = BadgeOverlayController()
    private var terminationSignal: (any DispatchSourceSignal)?

    private var isEnabled = false

    override init() {
        let displayActivityMonitor = DisplayActivityMonitor()
        displayDimming = DisplayDimmingController(
            defaults: DebugSupport.defaults,
            displays: DebugSupport.simulatesBrightness ? SimulatedDisplayBrightness() : SystemDisplayBrightness(),
            currentActivity: displayActivityMonitor.currentDisplayActivity
        )
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        logLaunch()
        connectControllers()
        configureStatusItem()
        updateStatusItem()
        observeWakeForSpacesWorkaround()
        observeTerminationSignal()
        DebugSupport.start(statusItem: statusItem)
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        displayDimming.displaysChanged()
        badgeOverlay.displaysChanged()
    }

    func applicationWillTerminate(_ notification: Notification) {
        disable()
        AppLog.log(.app, "Idleless terminated")
        AppLog.shared.flush()
    }

    private func connectControllers() {
        activity.accessibilityChanged = { [weak self] in
            self?.updateStatusItem()
        }
        activity.idleTimeChanged = { [weak self] idleSeconds in
            self?.displayDimming.evaluate(idleSeconds: idleSeconds)
        }
        activity.userDidInteract = { [weak self] in
            self?.displayDimming.userDidInteract()
        }
        displayDimming.awaitingInputChanged = { [weak self] isAwaitingInput in
            self?.activity.isAwaitingInput = isAwaitingInput
        }
        displayDimming.dimmedStateChanged = { [weak self] isDimmed in
            if isDimmed {
                self?.badgeOverlay.start()
            } else {
                self?.badgeOverlay.stop()
            }
        }
    }

    /// Quits on `kill` as from the menu. The default would leave the displays dimmed.
    private func observeTerminationSignal() {
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler {
            NSApp.terminate(nil)
        }
        source.activate()
        terminationSignal = source
    }

    private func observeWakeForSpacesWorkaround() {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        guard version.majorVersion == 27,
              version.minorVersion == 0,
              (0...1).contains(version.patchVersion) else { return }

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
            AppLog.log(.power, "Wake workaround: killall Dock exited with status \(process.terminationStatus)")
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
        AppLog.log(.app, "Idleless \(version) (\(build)) launched as pid \(process.processIdentifier) "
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

    // MARK: - Turning on and off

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
            AppLog.log(.app, "Idleless could not turn on: \(error.localizedDescription)")
            presentError(title: "Idleless Could Not Start", message: error.localizedDescription)
            return
        }

        isEnabled = true
        AppLog.log(.app, "Idleless turned on (\(displayDimming.settingsSummary))")
        displayDimming.setNoSleepActive(true)
        activity.start()
        updateStatusItem()

        guard !accessibility.isTrusted else { return }
        AppLog.log(.accessibility, "Accessibility access missing; prompting the user")
        accessibility.requestAccess()
        if accessibility.needsManualGrant {
            // After this click is dealt with, so the icon and the panel already show the new state. The
            // run loop, not the main queue, which would do nothing else until the alert is closed.
            RunLoop.main.perform(inModes: [.common]) { [weak self] in
                MainActor.assumeIsolated {
                    self?.presentAccessibilityInstructions()
                }
            }
        }
    }

    private func disable() {
        displayDimming.setNoSleepActive(false)
        guard isEnabled else { return }
        activity.stop()
        powerAssertion.disable()
        isEnabled = false
        AppLog.log(.app, "Idleless turned off")
        updateStatusItem()
    }

    // MARK: - Status item

    private func configureStatusItem() {
        panel.onClose = { [weak self] in
            self?.statusItem.button?.isHighlighted = false
            self?.panelContent = nil
            DebugSupport.log("panel closed")
        }
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        button.imagePosition = .imageOnly
        // VoiceOver's press is a left click, which only toggles Idleless.
        button.setAccessibilityCustomActions([
            NSAccessibilityCustomAction(name: "Show Settings") { [weak self] in
                self?.presentPanel()
                return true
            }
        ])
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        activity.noteUserActivity()

        if panel.isVisible {
            AppLog.log(.app, "Menu-bar icon clicked; closing panel")
            panel.close()
        } else if NSApp.currentEvent?.isSecondaryClick == true {
            AppLog.log(.app, "Menu-bar icon right-clicked; showing panel")
            presentPanel()
        } else {
            AppLog.log(.app, "Menu-bar icon left-clicked; toggling Idleless")
            toggle()
        }
    }

    private func updateStatusItem() {
        guard let button = statusItem.button else { return }
        let needsAccessibility = isEnabled && !accessibility.isTrusted
        let icon: StatusIcon = needsAccessibility ? .alert : isEnabled ? .on : .off
        let description = isEnabled ? "Idleless is on" : "Idleless is off"

        button.image = icon.image(accessibilityDescription: description)
        button.toolTip = "Idleless: \(isEnabled ? "On" : "Off")"
            + (needsAccessibility ? " — Accessibility access needed" : "")
        button.setAccessibilityLabel(description)
        button.setAccessibilityValue(needsAccessibility ? "Accessibility access needed" : nil)
        refreshPanel()
    }

    // MARK: - Panel

    private var panelState: PanelState {
        PanelState(
            isOn: isEnabled,
            needsAccessibility: !accessibility.isTrusted,
            isDimmingEnabled: displayDimming.isEnabled,
            dimmingDelayMinutes: displayDimming.delayMinutes,
            dimBrightness: displayDimming.dimBrightness,
            loginItemStatus: SMAppService.mainApp.status
        )
    }

    private func presentPanel() {
        guard !panel.isVisible, let button = statusItem.button else { return }
        let content = PanelContent(state: panelState, delegate: self)
        panel.present(content.view, below: button)
        guard panel.isVisible else { return }
        panelContent = content
        button.isHighlighted = true
        logPanel()
    }

    private func refreshPanel() {
        guard panel.isVisible, let panelContent else { return }
        let state = panelState
        guard !panelContent.update(to: state) else { return }
        let content = PanelContent(state: state, delegate: self)
        panel.replaceContent(content.view)
        self.panelContent = content
        logPanel()
    }

    private func logPanel() {
        guard let content = panel.contentView else { return }
        DebugSupport.logControls(in: content)
        DebugSupport.log("panel shown")
    }

    // MARK: - Alerts

    private func presentAccessibilityInstructions() {
        AppLog.log(.accessibility, "Showing how to grant Accessibility access in System Settings")
        NSApp.activate()
        if accessibility.makeInstructionsAlert().runModal() == .alertFirstButtonReturn {
            accessibility.openSettings()
        }
    }

    private func presentError(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        NSApp.activate()
        alert.runModal()
    }
}

// MARK: - PanelContentDelegate

extension AppDelegate: PanelContentDelegate {
    func panelDidSetIdleless(on: Bool) {
        if on != isEnabled { toggle() }
        // If it couldn't turn on, the switch goes back.
        refreshPanel()
    }

    func panelDidSetDimming(enabled: Bool) {
        displayDimming.isEnabled = enabled
    }

    func panelDidSetDimmingDelay(minutes: Int) {
        displayDimming.delayMinutes = minutes
    }

    func panelDidSetDimBrightness(_ brightness: Double, isFinal: Bool) {
        displayDimming.dimBrightness = brightness
        if isFinal {
            AppLog.log(.settings, "Dim brightness set to \(displayDimming.dimBrightness.percentText)")
        }
    }

    func panelDidChoosePreview() {
        AppLog.log(.app, "Preview Dimming chosen from panel")
        panel.close()
        activity.noteUserActivity()
        displayDimming.preview { [weak self] in
            self?.presentError(
                title: "Display Dimming Unavailable",
                message: "Idleless could not control the brightness of any connected display. Some external displays do not expose brightness control to macOS."
            )
        }
    }

    func panelDidChooseLaunchAtLogin() {
        changeLaunchAtLogin()
        refreshPanel()
    }

    private func changeLaunchAtLogin() {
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
            presentError(title: "Could Not Change Launch at Login", message: error.localizedDescription)
        }
    }

    func panelDidChooseAccessibilitySettings() {
        panel.close()
        if accessibility.needsManualGrant {
            presentAccessibilityInstructions()
        } else {
            accessibility.openSettings()
        }
    }

    func panelDidChooseQuit() {
        AppLog.log(.app, "Quit chosen from panel")
        panel.close()
        NSApp.terminate(nil)
    }
}

extension NSEvent {
    /// A right click, or a click with Control held, which macOS treats as one.
    var isSecondaryClick: Bool {
        type == .rightMouseDown || (type == .leftMouseDown && modifierFlags.contains(.control))
    }
}
