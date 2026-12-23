import AppKit
import CoreGraphics

/// The app's side of the end-to-end test (`script/e2e/run`). Everything here is off unless
/// `IDLELESS_DEBUG=1`:
///
/// - `IDLELESS_DEBUG=1` mirrors the log to stderr, each line starting with `[idleless]`, adds lines only the
///   test needs (each input event, where the controls are), and logs every event the app takes.
/// - `IDLELESS_STATE=<folder>` keeps the settings (`settings.plist`) there, so a test run never touches
///   the real ones.
/// - `IDLELESS_TICKS=<file>` appends `tick N` to the file every 50 ms from the main thread, the test
///   driver's clock.
/// - `IDLELESS_SIMULATED_BRIGHTNESS=1` replaces the displays' brightness with a value in memory: a
///   virtual machine's display has none to control.
/// - `IDLELESS_SECONDS_PER_MINUTE=<n>` shortens the minutes of the keep-awake and dimming delays.
enum DebugSupport {
    nonisolated private static let environment = ProcessInfo.processInfo.environment

    nonisolated static let isEnabled = environment["IDLELESS_DEBUG"] == "1"
    static let simulatesBrightness = isEnabled && environment["IDLELESS_SIMULATED_BRIGHTNESS"] == "1"

    static let secondsPerMinute: TimeInterval = isEnabled
        ? environment["IDLELESS_SECONDS_PER_MINUTE"].flatMap(TimeInterval.init) ?? 60
        : 60

    private static let stateFolder: URL? = isEnabled
        ? environment["IDLELESS_STATE"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        : nil
    static let defaults: UserDefaults = stateFolder
        .flatMap { UserDefaults(suiteName: $0.appendingPathComponent("settings").path) } ?? .standard

    private static var ticker: Timer?

    nonisolated static func log(_ message: @autoclosure () -> String) {
        guard isEnabled else { return }
        FileHandle.standardError.write(Data("[idleless] \(message())\n".utf8))
    }

    /// Logs the center of `rect` (in AppKit's screen coordinates) as the driver takes points: from
    /// the main display's top left.
    static func logPosition(of name: String, at rect: NSRect) {
        guard isEnabled, let mainScreen = NSScreen.screens.first else { return }
        log("\(name) at \(Int(rect.midX)),\(Int(mainScreen.frame.maxY - rect.midY))")
    }

    /// Logs where each control under `view` is, by its accessibility label: a slider's knob and its
    /// stops, counted from 1, and any other's center.
    static func logControls(in view: NSView) {
        guard isEnabled, let window = view.window else { return }
        for subview in view.subviews {
            if let control = subview as? NSControl, control.action != nil,
               let label = control.accessibilityLabel() {
                let rect = ((control as? NSSlider)?.cell as? NSSliderCell)?
                    .knobRect(flipped: control.isFlipped) ?? control.bounds
                logPosition(of: "control \(label)",
                            at: window.convertToScreen(control.convert(rect, to: nil)))
                if let slider = control as? NSSlider {
                    for index in 0..<slider.numberOfTickMarks {
                        logPosition(of: "control \(label) stop \(index + 1)",
                                    at: window.convertToScreen(slider.convert(slider.rectOfTickMark(at: index), to: nil)))
                    }
                }
            }
            logControls(in: subview)
        }
    }

    /// Starts ticking, and logging where the status item is each time macOS moves it.
    static func start(statusItem: NSStatusItem) {
        guard isEnabled, ticker == nil else { return }
        var ticks: FileHandle?
        if let path = environment["IDLELESS_TICKS"] {
            if !FileManager.default.fileExists(atPath: path) {
                FileManager.default.createFile(atPath: path, contents: nil)
            }
            ticks = FileHandle(forWritingAtPath: path)
        }
        var count = 0
        var lastRect = NSRect.null
        ticker = .onMain(after: 0.05, repeats: true) {
            count += 1
            if let ticks {
                _ = try? ticks.seekToEnd()
                try? ticks.write(contentsOf: Data("tick \(count)\n".utf8))
            }
            if let button = statusItem.button, let window = button.window {
                let rect = window.convertToScreen(button.convert(button.bounds, to: nil))
                if rect != lastRect {
                    lastRect = rect
                    logPosition(of: "status item", at: rect)
                }
            }
        }
    }
}

/// Logs each event as the app takes it off its queue: `input TAG KIND[ CODE] t=SECONDS`. TAG is the
/// number the test's driver put on the event, or 0 for anyone else's, whose key code is left out.
/// The driver posts an event again when it looks lost, so a tag seen before is dropped.
///
/// This overrides `nextEvent` rather than adding a local event monitor because monitors don't see
/// what a control takes while it tracks the mouse, such as a switch's mouse-up.
final class InputLoggingApplication: NSApplication {
    /// The top 16 bits of `eventSourceUserData` on the driver's events; the tag is the 48 below.
    private static let marker: Int64 = 0x7E2E
    private var takenTags: Set<Int64> = []

    override func nextEvent(
        matching mask: NSEvent.EventTypeMask,
        until expiration: Date?,
        inMode mode: RunLoop.Mode,
        dequeue: Bool
    ) -> NSEvent? {
        while true {
            let event = super.nextEvent(matching: mask, until: expiration, inMode: mode, dequeue: dequeue)
            guard dequeue, let event, !take(event) else { return event }
        }
    }

    /// Logs an event, and says whether the app should have it: not when it's a copy.
    private func take(_ event: NSEvent) -> Bool {
        guard let kind = Self.name(of: event.type) else { return true }
        let field = event.cgEvent?.getIntegerValueField(.eventSourceUserData) ?? 0
        let tag = field >> 48 == Self.marker ? field & 0xFFFF_FFFF_FFFF : 0
        if tag == 0, event.type == .mouseMoved || event.type == .leftMouseDragged { return true }

        let isKeyboard = [.keyDown, .keyUp, .flagsChanged].contains(event.type)
        let code = isKeyboard && tag != 0 ? " \(event.keyCode)" : ""
        let isFirst = tag == 0 || takenTags.insert(tag).inserted
        let time = String(format: "%.3f", Date().timeIntervalSince1970)
        DebugSupport.log("input \(tag) \(kind)\(code)\(isFirst ? "" : " again, dropped") t=\(time)")
        return isFirst
    }

    private static func name(of type: NSEvent.EventType) -> String? {
        switch type {
        case .keyDown: return "key-down"
        case .keyUp: return "key-up"
        case .flagsChanged: return "flags"
        case .leftMouseDown: return "mouse-down"
        case .leftMouseUp: return "mouse-up"
        case .rightMouseDown: return "right-mouse-down"
        case .rightMouseUp: return "right-mouse-up"
        case .otherMouseDown: return "other-mouse-down"
        case .otherMouseUp: return "other-mouse-up"
        case .leftMouseDragged: return "mouse-dragged"
        case .mouseMoved: return "mouse-moved"
        case .scrollWheel: return "scroll"
        default: return nil
        }
    }
}
