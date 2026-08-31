import AppKit
import CoreGraphics

final class ActivityController {
    // Apps commonly mark an untouched desktop idle after about five minutes.
    // Posting at four minutes leaves time for a delayed timer tick.
    private let eventInterval: TimeInterval = 4 * 60
    private let pollInterval: TimeInterval = 5
    private let anyInputEvent = CGEventType(rawValue: UInt32.max)!

    private var timer: Timer?
    private(set) var accessibilityAvailable = false
    var accessibilityChanged: ((Bool) -> Void)?

    func start() {
        guard timer == nil else { return }
        checkActivity()

        let timer = Timer(timeInterval: pollInterval, repeats: true) { [weak self] _ in
            self?.checkActivity()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func checkActivity() {
        let trusted = AXIsProcessTrusted()
        if trusted != accessibilityAvailable {
            accessibilityAvailable = trusted
            accessibilityChanged?(trusted)
        }

        guard trusted else { return }

        let idleSeconds = CGEventSource.secondsSinceLastEventType(
            .combinedSessionState,
            eventType: anyInputEvent
        )
        guard idleSeconds >= eventInterval else { return }

        postStationaryMouseMove()
    }

    private func postStationaryMouseMove() {
        guard let location = CGEvent(source: nil)?.location else { return }
        let source = CGEventSource(stateID: .hidSystemState)
        let event = CGEvent(
            mouseEventSource: source,
            mouseType: .mouseMoved,
            mouseCursorPosition: location,
            mouseButton: .left
        )
        event?.post(tap: .cghidEventTap)
    }

    deinit {
        stop()
    }
}

