import AppKit
import ServiceManagement

/// What the panel shows.
struct PanelState {
    var isOn: Bool
    var needsAccessibility: Bool
    var keepAwakeIntervalMinutes: Int
    var isDimmingEnabled: Bool
    var dimmingDelayMinutes: Int
    var dimBrightness: Double
    var loginItemStatus: SMAppService.Status

    var loginItemNote: String? {
        loginItemStatus == .requiresApproval ? "Approval required in System Settings" : nil
    }
}

/// What the panel's controls do.
protocol PanelContentDelegate: AnyObject {
    func panelDidSetIdleless(on: Bool)
    func panelDidSetKeepAwakeInterval(minutes: Int)
    func panelDidSetDimming(enabled: Bool)
    func panelDidSetDimmingDelay(minutes: Int)
    /// `isFinal` is false while the slider is still being dragged.
    func panelDidSetDimBrightness(_ brightness: Double, isFinal: Bool)
    func panelDidChooseLaunchAtLogin()
    func panelDidChoosePreview()
    func panelDidChooseAccessibilitySettings()
    func panelDidChooseAbout()
    func panelDidChooseQuit()
}

/// The panel's rows. The delegate changes the state, and passes it back with `update`.
final class PanelContent: NSObject {
    private(set) var view = NSView()

    private weak var delegate: (any PanelContentDelegate)?
    private let loginItemNote: String?
    private let enabledSwitch = NSSwitch()
    private let statusRow = PanelRowButton(title: "", symbolName: nil)
    private let intervalPopUp = NSPopUpButton(frame: .zero, pullsDown: false)
    private let dimmingSwitch = NSSwitch()
    private let delayPopUp = NSPopUpButton(frame: .zero, pullsDown: false)
    private let brightnessValue = NSTextField(labelWithString: "")
    private let brightnessSlider = NSSlider(value: 1, minValue: 1, maxValue: 100, target: nil, action: nil)
    private let loginSwitch = NSSwitch()

    init(state: PanelState, delegate: any PanelContentDelegate) {
        self.delegate = delegate
        loginItemNote = state.loginItemNote
        super.init()

        let builder = PanelContentBuilder()
        builder.add(makeHeader())
        builder.add(statusRow)
        Self.addMinutes(ActivityController.availableIntervalMinutes, to: intervalPopUp)
        builder.add(makeRow("Simulate Activity After", intervalPopUp, #selector(changeInterval)))

        builder.addSeparator()
        builder.addSectionHeader("Display Dimming")
        builder.add(makeRow("Enable Display Dimming", dimmingSwitch, #selector(changeDimming)))
        Self.addMinutes(DisplayDimmingController.availableDelayMinutes, to: delayPopUp)
        builder.add(makeRow("Dim After", delayPopUp, #selector(changeDelay)))
        builder.add(makeBrightnessRow())
        builder.add(PanelRowButton(
            title: "Preview Dimming",
            symbolName: "play.fill",
            target: self,
            action: #selector(choosePreview)
        ))

        builder.addSeparator()
        builder.addSectionHeader("General")
        builder.add(makeRow("Launch at Login", note: loginItemNote, loginSwitch, #selector(chooseLaunchAtLogin)))

        builder.addSeparator()
        builder.add(PanelRowButton(
            title: "About Idleless",
            symbolName: "info.circle",
            target: self,
            action: #selector(chooseAbout)
        ))
        builder.add(PanelRowButton(
            title: "Quit Idleless",
            symbolName: "power",
            target: self,
            action: #selector(chooseQuit)
        ))
        view = builder.build()
        update(to: state)
    }

    /// Returns false if the rows themselves have to change, which takes a new `PanelContent`.
    @discardableResult
    func update(to state: PanelState) -> Bool {
        guard state.loginItemNote == loginItemNote else { return false }
        Self.set(enabledSwitch, on: state.isOn)
        updateStatusRow(state)
        intervalPopUp.selectItem(withTag: state.keepAwakeIntervalMinutes)
        Self.set(dimmingSwitch, on: state.isDimmingEnabled)
        delayPopUp.selectItem(withTag: state.dimmingDelayMinutes)
        brightnessSlider.doubleValue = state.dimBrightness * 100
        brightnessValue.stringValue = state.dimBrightness.percentText
        Self.set(loginSwitch, on: state.loginItemStatus == .enabled)
        return true
    }

    private static func addMinutes(_ choices: [Int], to popUp: NSPopUpButton) {
        for minutes in choices {
            popUp.addItem(withTitle: minutes == 1 ? "1 Minute" : "\(minutes) Minutes")
            popUp.lastItem?.tag = minutes
        }
    }

    private static func set(_ control: NSSwitch, on: Bool) {
        let state: NSControl.StateValue = on ? .on : .off
        if control.state != state {
            control.state = state
        }
    }

    private func updateStatusRow(_ state: PanelState) {
        let needsAccess = state.isOn && state.needsAccessibility
        if needsAccess {
            statusRow.title = "Accessibility Access Needed…"
            statusRow.symbolName = "exclamationmark.triangle.fill"
        } else if state.isOn {
            statusRow.title = "Active — Mac Will Stay Awake"
            statusRow.symbolName = "checkmark.circle.fill"
        } else {
            statusRow.title = "Inactive"
            statusRow.icon = StatusIcon.off.image()
        }
        statusRow.toolTip = needsAccess ? "Open Privacy & Security settings" : nil
        statusRow.isInteractive = needsAccess
        statusRow.target = needsAccess ? self : nil
        statusRow.action = needsAccess ? #selector(chooseAccessibilitySettings) : nil
    }

    // MARK: - Actions

    @objc private func changeIdleless() {
        delegate?.panelDidSetIdleless(on: enabledSwitch.state == .on)
    }

    @objc private func changeInterval() {
        delegate?.panelDidSetKeepAwakeInterval(minutes: intervalPopUp.selectedTag())
    }

    @objc private func changeDimming() {
        delegate?.panelDidSetDimming(enabled: dimmingSwitch.state == .on)
    }

    @objc private func changeDelay() {
        delegate?.panelDidSetDimmingDelay(minutes: delayPopUp.selectedTag())
    }

    @objc private func changeBrightness() {
        let brightness = brightnessSlider.doubleValue / 100
        brightnessValue.stringValue = brightness.percentText
        let eventType = NSApp.currentEvent?.type
        delegate?.panelDidSetDimBrightness(
            brightness,
            isFinal: eventType != .leftMouseDown && eventType != .leftMouseDragged
        )
    }

    @objc private func chooseLaunchAtLogin() { delegate?.panelDidChooseLaunchAtLogin() }
    @objc private func choosePreview() { delegate?.panelDidChoosePreview() }
    @objc private func chooseAccessibilitySettings() { delegate?.panelDidChooseAccessibilitySettings() }
    @objc private func chooseAbout() { delegate?.panelDidChooseAbout() }
    @objc private func chooseQuit() { delegate?.panelDidChooseQuit() }

    // MARK: - Rows

    private func makeHeader() -> NSView {
        let header = NSView(frame: NSRect(x: 0, y: 0, width: PanelLayout.width, height: 40))
        let title = Self.makeLabel("Idleless", font: PanelFont.title)
        title.frame = NSRect(x: PanelLayout.horizontalInset, y: 12, width: 190, height: PanelLayout.lineHeight)
        header.addSubview(title)
        place(enabledSwitch, in: header, label: "Enable Idleless", action: #selector(changeIdleless))
        return header
    }

    /// A label, with a note under it if there is one, and a control on the right.
    private func makeRow(_ title: String, note: String? = nil, _ control: NSControl, _ action: Selector) -> NSView {
        let row = NSView(frame: NSRect(x: 0, y: 0, width: PanelLayout.width, height: note == nil ? 38 : 48))
        place(control, in: row, label: title, action: action)

        let textWidth = control.frame.minX - PanelLayout.horizontalInset - 12
        let label = Self.makeLabel(title, font: PanelFont.item)
        label.frame = NSRect(
            x: PanelLayout.horizontalInset,
            y: note == nil ? 11 : 24,
            width: textWidth,
            height: PanelLayout.lineHeight
        )
        row.addSubview(label)

        if let note {
            let noteLabel = Self.makeLabel(note, font: PanelFont.note, color: .secondaryLabelColor)
            noteLabel.frame = NSRect(x: PanelLayout.horizontalInset, y: 7, width: textWidth, height: 14)
            row.addSubview(noteLabel)
        }
        return row
    }

    /// Puts a control at the right of its row.
    private func place(_ control: NSControl, in row: NSView, label: String, action: Selector) {
        control.target = self
        control.action = action
        control.setAccessibilityLabel(label)
        control.sizeToFit()
        control.frame.origin = NSPoint(
            x: PanelLayout.width - PanelLayout.horizontalInset - control.frame.width,
            y: (row.frame.height - control.frame.height) / 2
        )
        row.addSubview(control)
    }

    private func makeBrightnessRow() -> NSView {
        let row = NSView(frame: NSRect(x: 0, y: 0, width: PanelLayout.width, height: 58))
        let left = PanelLayout.horizontalInset
        let right = PanelLayout.width - PanelLayout.horizontalInset

        let label = Self.makeLabel("Dim Brightness", font: PanelFont.item)
        label.frame = NSRect(x: left, y: 35, width: right - left - 60, height: PanelLayout.lineHeight)

        brightnessValue.font = .monospacedDigitSystemFont(ofSize: PanelFont.item.pointSize, weight: .regular)
        brightnessValue.textColor = .secondaryLabelColor
        brightnessValue.alignment = .right
        brightnessValue.frame = NSRect(x: right - 60, y: 35, width: 60, height: PanelLayout.lineHeight)

        let iconSize: CGFloat = 18
        let lowIcon = Self.makeSymbolView("sun.min", pointSize: 12)
        lowIcon.frame = NSRect(x: left, y: 8, width: iconSize, height: iconSize)
        let highIcon = Self.makeSymbolView("sun.max", pointSize: 14)
        highIcon.frame = NSRect(x: right - iconSize, y: 8, width: iconSize, height: iconSize)

        brightnessSlider.target = self
        brightnessSlider.action = #selector(changeBrightness)
        brightnessSlider.isContinuous = true
        brightnessSlider.setAccessibilityLabel("Dim Brightness")
        let sliderX = lowIcon.frame.maxX + 6
        brightnessSlider.frame = NSRect(x: sliderX, y: 7, width: highIcon.frame.minX - 6 - sliderX, height: 20)

        for subview in [label, brightnessValue, lowIcon, highIcon, brightnessSlider] {
            row.addSubview(subview)
        }
        return row
    }

    private static func makeLabel(_ text: String, font: NSFont, color: NSColor = .labelColor) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = font
        label.textColor = color
        label.lineBreakMode = .byTruncatingTail
        return label
    }

    private static func makeSymbolView(_ name: String, pointSize: CGFloat) -> NSImageView {
        let view = NSImageView()
        view.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        view.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
        view.imageScaling = .scaleProportionallyDown
        view.contentTintColor = .secondaryLabelColor
        return view
    }
}
