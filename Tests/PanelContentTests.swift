import AppKit

@main
private enum PanelContentTests {
    private final class Recorder: NSObject, PanelContentDelegate {
        var calls: [String] = []
        func panelDidSetIdleless(on: Bool) { calls.append("idleless \(on)") }
        func panelDidSetKeepAwakeInterval(minutes: Int) { calls.append("interval \(minutes)") }
        func panelDidSetDimming(enabled: Bool) { calls.append("dimming \(enabled)") }
        func panelDidSetDimmingDelay(minutes: Int) { calls.append("delay \(minutes)") }
        func panelDidSetDimBrightness(_ brightness: Double, isFinal: Bool) {
            calls.append("brightness \(brightness.percentText)")
        }
        func panelDidChooseLaunchAtLogin() { calls.append("login") }
        func panelDidChoosePreview() { calls.append("preview") }
        func panelDidChooseAccessibilitySettings() { calls.append("accessibility") }
        func panelDidChooseAbout() { calls.append("about") }
        func panelDidChooseQuit() { calls.append("quit") }
        @objc func press() { calls.append("press") }
    }

    static func main() {
        NSApplication.shared.setActivationPolicy(.accessory)
        showsStateAndReportsChanges()
        rowActsLikeAButton()
        recognizesSecondaryClicks()
        print("PanelContentTests passed")
    }

    private static func showsStateAndReportsChanges() {
        // On: the icon of the off state is in the app's bundle, which a test doesn't have.
        var state = PanelState(
            isOn: true, needsAccessibility: false, keepAwakeIntervalMinutes: 4, isDimmingEnabled: true,
            dimmingDelayMinutes: 5, dimBrightness: 0.42, loginItemStatus: .notFound
        )
        let recorder = Recorder()
        let content = PanelContent(state: state, delegate: recorder)
        func control<Control: NSControl>(_ label: String) -> Control {
            controls(in: content.view).first { $0.accessibilityLabel() == label } as! Control
        }

        let idleless: NSSwitch = control("Enable Idleless")
        let interval: MinutesSlider = control("Simulate Activity After")
        let delay: MinutesSlider = control("Dim After")
        let brightness: NSSlider = control("Dim Brightness")
        let about: PanelRowButton = control("About Idleless")
        let status: PanelRowButton = control("Active — Mac Will Stay Awake")
        precondition(idleless.state == .on)
        precondition(interval.minutes == 4)
        precondition(delay.minutes == 5 && delay.accessibilityValueDescription() == "5 minutes")
        precondition(brightness.doubleValue == 42)
        precondition(status.accessibilityRole() == .staticText && !status.accessibilityPerformPress())

        idleless.performClick(nil)
        interval.minutes = 10
        interval.sendAction(interval.action, to: interval.target)
        interval.sendAction(interval.action, to: interval.target) // a drag that stays on its stop
        delay.minutes = 30
        delay.sendAction(delay.action, to: delay.target)
        brightness.doubleValue = 60
        brightness.sendAction(brightness.action, to: brightness.target)
        precondition(about.accessibilityPerformPress())
        precondition(recorder.calls == ["idleless false", "interval 10", "delay 30", "brightness 60%", "about"])

        state.needsAccessibility = true
        precondition(content.update(to: state))
        precondition(idleless.state == .on, "The state decides, not the click")
        precondition(status.accessibilityRole() == .button && status.accessibilityPerformPress())
        precondition(recorder.calls.last == "accessibility")

        state.loginItemStatus = .requiresApproval
        precondition(!content.update(to: state), "The note takes a taller row")
    }

    private static func rowActsLikeAButton() {
        let recorder = Recorder()
        let row = PanelRowButton(title: "Row", symbolName: nil, target: recorder, action: #selector(Recorder.press))
        let inside = NSPoint(x: 20, y: 10)
        let outside = NSPoint(x: 20, y: 200)

        row.mouseDown(with: mouse(.leftMouseDown, at: inside))
        row.mouseUp(with: mouse(.leftMouseUp, at: inside))
        precondition(recorder.calls.count == 1)

        row.mouseDown(with: mouse(.leftMouseDown, at: inside))
        row.mouseDragged(with: mouse(.leftMouseDragged, at: outside))
        row.mouseUp(with: mouse(.leftMouseUp, at: outside))
        precondition(recorder.calls.count == 1, "Let go outside, it does nothing")

        row.keyDown(with: key(" "))
        row.keyDown(with: key("\r"))
        precondition(recorder.calls.count == 3)

        row.isInteractive = false
        row.mouseDown(with: mouse(.leftMouseDown, at: inside))
        row.mouseUp(with: mouse(.leftMouseUp, at: inside))
        precondition(recorder.calls.count == 3 && !row.acceptsFirstResponder)
    }

    private static func recognizesSecondaryClicks() {
        precondition(mouse(.rightMouseDown, at: .zero).isSecondaryClick)
        precondition(mouse(.leftMouseDown, at: .zero, .control).isSecondaryClick)
        precondition(!mouse(.leftMouseDown, at: .zero).isSecondaryClick)
    }

    private static func controls(in view: NSView) -> [NSControl] {
        view.subviews.flatMap { subview in
            (subview as? NSControl).map { $0.target == nil && !($0 is PanelRowButton) ? [] : [$0] } ?? controls(in: subview)
        }
    }

    private static func mouse(
        _ type: NSEvent.EventType, at point: NSPoint, _ modifiers: NSEvent.ModifierFlags = []
    ) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: modifiers, timestamp: 0,
            windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        )!
    }

    private static func key(_ characters: String) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
            characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: 0
        )!
    }
}
