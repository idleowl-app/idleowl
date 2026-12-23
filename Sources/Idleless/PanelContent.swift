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
    private let intervalValue = NSTextField(labelWithString: "")
    private let intervalSlider = MinutesSlider(choices: ActivityController.availableIntervalMinutes)
    private let dimmingSwitch = NSSwitch()
    private let delayValue = NSTextField(labelWithString: "")
    private let delaySlider = MinutesSlider(choices: DisplayDimmingController.availableDelayMinutes)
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
        builder.add(makeSliderRow("Simulate Activity After", intervalValue, intervalSlider, #selector(changeInterval)))

        builder.addSeparator()
        builder.addSectionHeader("Display Dimming")
        builder.add(makeRow("Enable Display Dimming", dimmingSwitch, #selector(changeDimming)))
        builder.add(makeSliderRow("Dim After", delayValue, delaySlider, #selector(changeDelay)))
        builder.add(makeSliderRow(
            "Dim Brightness", brightnessValue, brightnessSlider, #selector(changeBrightness),
            icons: (low: "sun.min", high: "sun.max")
        ))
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
        intervalSlider.minutes = state.keepAwakeIntervalMinutes
        intervalValue.stringValue = intervalSlider.minutes.minutesText
        Self.set(dimmingSwitch, on: state.isDimmingEnabled)
        delaySlider.minutes = state.dimmingDelayMinutes
        delayValue.stringValue = delaySlider.minutes.minutesText
        brightnessSlider.doubleValue = state.dimBrightness * 100
        brightnessValue.stringValue = state.dimBrightness.percentText
        Self.set(loginSwitch, on: state.loginItemStatus == .enabled)
        return true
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
        // A drag reports each move, also between two stops.
        guard intervalSlider.minutes.minutesText != intervalValue.stringValue else { return }
        intervalValue.stringValue = intervalSlider.minutes.minutesText
        delegate?.panelDidSetKeepAwakeInterval(minutes: intervalSlider.minutes)
    }

    @objc private func changeDimming() {
        delegate?.panelDidSetDimming(enabled: dimmingSwitch.state == .on)
    }

    @objc private func changeDelay() {
        guard delaySlider.minutes.minutesText != delayValue.stringValue else { return }
        delayValue.stringValue = delaySlider.minutes.minutesText
        delegate?.panelDidSetDimmingDelay(minutes: delaySlider.minutes)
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

    /// A label and the slider's value, with the slider under them, between two symbols if it has any.
    private func makeSliderRow(
        _ title: String, _ value: NSTextField, _ slider: NSSlider, _ action: Selector,
        icons: (low: String, high: String)? = nil
    ) -> NSView {
        let row = NSView(frame: NSRect(x: 0, y: 0, width: PanelLayout.width, height: 58))
        let left = PanelLayout.horizontalInset
        let right = PanelLayout.width - PanelLayout.horizontalInset

        let label = Self.makeLabel(title, font: PanelFont.item)
        label.frame = NSRect(x: left, y: 35, width: right - left - 60, height: PanelLayout.lineHeight)
        row.addSubview(label)

        value.font = .monospacedDigitSystemFont(ofSize: PanelFont.item.pointSize, weight: .regular)
        value.textColor = .secondaryLabelColor
        value.alignment = .right
        value.frame = NSRect(x: right - 60, y: 35, width: 60, height: PanelLayout.lineHeight)
        row.addSubview(value)

        slider.target = self
        slider.action = action
        slider.isContinuous = true
        slider.setAccessibilityLabel(title)
        var track = left...right
        if let icons {
            let iconSize: CGFloat = 18
            let lowIcon = Self.makeSymbolView(icons.low, pointSize: 12)
            lowIcon.frame = NSRect(x: left, y: 8, width: iconSize, height: iconSize)
            let highIcon = Self.makeSymbolView(icons.high, pointSize: 14)
            highIcon.frame = NSRect(x: right - iconSize, y: 8, width: iconSize, height: iconSize)
            row.addSubview(lowIcon)
            row.addSubview(highIcon)
            track = (lowIcon.frame.maxX + 6)...(highIcon.frame.minX - 6)
        }
        slider.frame = NSRect(x: track.lowerBound, y: 7, width: track.upperBound - track.lowerBound, height: 20)
        row.addSubview(slider)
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

/// A slider with a stop for each of the choices, evenly spaced however far apart they are.
final class MinutesSlider: NSSlider {
    private let choices: [Int]

    init(choices: [Int]) {
        self.choices = choices
        super.init(frame: .zero)
        minValue = 0
        maxValue = Double(choices.count - 1)
        numberOfTickMarks = choices.count
        allowsTickMarkValuesOnly = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("MinutesSlider does not support NSCoding")
    }

    var minutes: Int {
        get { choices[Int(doubleValue.rounded())] }
        set { doubleValue = Double(choices.firstIndex(of: newValue) ?? 0) }
    }

    /// VoiceOver would read the number of the stop.
    override func accessibilityValueDescription() -> String? {
        minutes == 1 ? "1 minute" : "\(minutes) minutes"
    }
}

private extension Int {
    var minutesText: String { "\(self) min" }
}
