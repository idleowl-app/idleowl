import AppKit
import CoreGraphics

final class ActivityController {
    // Apps commonly mark an untouched desktop idle after about five minutes.
    // Posting at four minutes leaves time for a delayed timer tick.
    private let eventInterval: TimeInterval = 4 * 60
    private let pollInterval: TimeInterval = 5
    private let anyInputEvent = CGEventType(rawValue: UInt32.max)!
    private let syntheticEventMarker: Int64 = 0x5A5A
    private let monitoredEvents: NSEvent.EventTypeMask = [
        .leftMouseDown,
        .leftMouseUp,
        .rightMouseDown,
        .rightMouseUp,
        .otherMouseDown,
        .otherMouseUp,
        .mouseMoved,
        .leftMouseDragged,
        .rightMouseDragged,
        .otherMouseDragged,
        .scrollWheel,
        .keyDown,
        .flagsChanged,
        .tabletPoint,
        .tabletProximity
    ]

    private var timer: Timer?
    private var inactiveObservationTimer: Timer?
    private var globalEventMonitor: Any?
    private var localEventMonitor: Any?
    private var lastUserActivity = ProcessInfo.processInfo.systemUptime
    private var lastSyntheticActivity = ProcessInfo.processInfo.systemUptime
    private(set) var accessibilityAvailable = false
    var accessibilityChanged: ((Bool) -> Void)?
    var idleTimeChanged: ((TimeInterval) -> Void)?
    var userDidInteract: (() -> Void)?

    func start() {
        guard timer == nil else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let systemIdle = CGEventSource.secondsSinceLastEventType(
            .combinedSessionState,
            eventType: anyInputEvent
        )
        lastUserActivity = now - systemIdle
        lastSyntheticActivity = lastUserActivity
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

    func startObservingUserActivity() {
        guard inactiveObservationTimer == nil else { return }
        installEventMonitors()

        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.checkActivityWhileInactive()
        }
        RunLoop.main.add(timer, forMode: .common)
        inactiveObservationTimer = timer
    }

    func stopObservingUserActivity() {
        inactiveObservationTimer?.invalidate()
        inactiveObservationTimer = nil
        removeEventMonitors()
    }

    func noteUserActivity() {
        recordUserActivity(at: ProcessInfo.processInfo.systemUptime)
    }

    private func checkActivity() {
        let trusted = AXIsProcessTrusted()
        if trusted != accessibilityAvailable {
            accessibilityAvailable = trusted
            accessibilityChanged?(trusted)
        }

        let now = ProcessInfo.processInfo.systemUptime

        // Without Accessibility access there are no synthetic events, so the
        // system idle clock remains a reliable fallback for dimming/wake state.
        if !trusted {
            let systemIdle = CGEventSource.secondsSinceLastEventType(
                .combinedSessionState,
                eventType: anyInputEvent
            )
            let observedActivity = now - systemIdle
            if observedActivity > lastUserActivity + 0.5 {
                recordUserActivity(at: observedActivity)
            }
        }

        let idleSeconds = max(0, now - lastUserActivity)
        idleTimeChanged?(idleSeconds)

        guard trusted, now - lastSyntheticActivity >= eventInterval else { return }

        postStationaryMouseMove()
        lastSyntheticActivity = now
    }

    private func checkActivityWhileInactive() {
        // The event monitor cannot see keyboard input before Accessibility is
        // granted. While ZZZ is off there are no synthetic events, so polling
        // fills that gap for Preview Dimming without creating false wakes.
        guard timer == nil, !AXIsProcessTrusted() else { return }

        let now = ProcessInfo.processInfo.systemUptime
        let systemIdle = CGEventSource.secondsSinceLastEventType(
            .combinedSessionState,
            eventType: anyInputEvent
        )
        let observedActivity = now - systemIdle
        if observedActivity > lastUserActivity + 0.1 {
            recordUserActivity(at: observedActivity)
        }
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
        event?.setIntegerValueField(.eventSourceUserData, value: syntheticEventMarker)
        event?.post(tap: .cghidEventTap)
    }

    private func installEventMonitors() {
        guard globalEventMonitor == nil, localEventMonitor == nil else { return }

        globalEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: monitoredEvents) {
            [weak self] event in
            self?.handle(event)
        }
        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: monitoredEvents) {
            [weak self] event in
            self?.handle(event)
            return event
        }
    }

    private func removeEventMonitors() {
        if let globalEventMonitor {
            NSEvent.removeMonitor(globalEventMonitor)
            self.globalEventMonitor = nil
        }
        if let localEventMonitor {
            NSEvent.removeMonitor(localEventMonitor)
            self.localEventMonitor = nil
        }
    }

    private func handle(_ event: NSEvent) {
        if event.cgEvent?.getIntegerValueField(.eventSourceUserData) == syntheticEventMarker {
            return
        }

        if Thread.isMainThread {
            recordUserActivity(at: ProcessInfo.processInfo.systemUptime)
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.recordUserActivity(at: ProcessInfo.processInfo.systemUptime)
            }
        }
    }

    private func recordUserActivity(at uptime: TimeInterval) {
        lastUserActivity = uptime
        lastSyntheticActivity = uptime
        idleTimeChanged?(0)
        userDidInteract?()
    }

    deinit {
        stop()
        stopObservingUserActivity()
    }
}
