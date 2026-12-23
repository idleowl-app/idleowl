import AppKit

/// What `ActivityController` needs of macOS. The unit tests put their own in its place.
struct ActivitySystem {
    var uptime: () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    var idleSeconds: () -> TimeInterval = {
        CGEventSource.secondsSinceLastEventType(
            .combinedSessionState,
            eventType: CGEventType(rawValue: UInt32.max)! // kCGAnyInputEventType
        )
    }
    var isTrusted: () -> Bool = { AXIsProcessTrusted() }
    /// Posts a mouse move to where the pointer already is, and returns that point, or nil if it couldn't.
    var postStationaryMouseMove: () -> CGPoint? = { ActivityController.postStationaryMouseMove() }
}

/// Watches for the user's input, and posts the keep-awake event when there has been none for a while.
///
/// It observes input only while it has a use for it: when Idleless is on, or while a preview waits for
/// input. Otherwise Idleless sees no keys and isn't woken by each move of the mouse.
final class ActivityController {
    private static let intervalMinutesKey = "keepAwakeIntervalMinutes"
    static let availableIntervalMinutes = [1, 2, 3, 4, 5, 10, 15]
    // Apps commonly mark an untouched desktop idle after about five minutes.
    // Posting at four minutes leaves time for a delayed timer tick.
    private static let defaultIntervalMinutes = 4
    private static let pollInterval: TimeInterval = 5
    // Input arrives continuously while the user is active; only log input that
    // ends a noticeable idle period so the log stays readable.
    private static let loggedIdleThreshold: TimeInterval = 10
    /// How much later than the last known event the system's idle clock must point to for a new one.
    private static let idleClockSlack: TimeInterval = 0.25
    private static let syntheticEventMarker: Int64 = 0x5A5A
    /// `NX_SUBTYPE_AUX_CONTROL_BUTTONS`: the volume, brightness and media keys.
    private static let mediaKeySubtype: Int16 = 8
    private static let monitoredEvents: NSEvent.EventTypeMask = [
        .leftMouseDown, .leftMouseUp, .leftMouseDragged,
        .rightMouseDown, .rightMouseUp, .rightMouseDragged,
        .otherMouseDown, .otherMouseUp, .otherMouseDragged,
        .mouseMoved, .scrollWheel,
        .gesture, .magnify, .smartMagnify, .rotate, .swipe,
        .keyDown, .flagsChanged, .systemDefined,
        .tabletPoint, .tabletProximity
    ]

    private let defaults: UserDefaults
    private let system: ActivitySystem
    private var pollTimer: Timer?
    private var fallbackTimer: Timer?
    private var eventMonitors: [Any] = []
    private var lastUserActivity: TimeInterval
    /// When the system's idle clock was last reset, by the user or by the keep-awake event.
    private var lastActivity: TimeInterval
    private var hasReportedPostFailure = false
    private var accessibilityAvailable = false

    var accessibilityChanged: (() -> Void)?
    var idleTimeChanged: ((TimeInterval) -> Void)?
    var userDidInteract: (() -> Void)?

    /// Whether something, such as dimmed displays, waits for the user's next input.
    var isAwaitingInput = false {
        didSet {
            guard isAwaitingInput != oldValue else { return }
            updateObservation()
        }
    }

    init(defaults: UserDefaults, system: ActivitySystem = ActivitySystem()) {
        self.defaults = defaults
        self.system = system
        lastUserActivity = system.uptime()
        lastActivity = lastUserActivity
        defaults.register(defaults: [Self.intervalMinutesKey: Self.defaultIntervalMinutes])
    }

    /// How long without input before the keep-awake event is posted, and then between one and the next.
    var intervalMinutes: Int {
        get {
            let minutes = defaults.integer(forKey: Self.intervalMinutesKey)
            return Self.availableIntervalMinutes.contains(minutes) ? minutes : Self.defaultIntervalMinutes
        }
        set {
            defaults.set(newValue, forKey: Self.intervalMinutesKey)
            AppLog.log(.settings, "Keep-awake interval set to \(newValue) min")
        }
    }

    private var eventInterval: TimeInterval {
        TimeInterval(intervalMinutes) * DebugSupport.secondsPerMinute
    }

    var isRunning: Bool { pollTimer != nil }

    var isObservingInput: Bool { !eventMonitors.isEmpty }

    func start() {
        guard !isRunning else { return }
        let systemIdle = system.idleSeconds()
        lastUserActivity = system.uptime() - systemIdle
        lastActivity = lastUserActivity
        AppLog.log(.input, "Keep-awake polling started (system idle \(Int(systemIdle)) s; "
            + "stationary mouse event every \(Int(eventInterval)) s of inactivity)")
        pollTimer = .onMain(after: Self.pollInterval, repeats: true, tolerance: 0.5) { [weak self] in
            self?.poll()
        }
        updateObservation()
        poll()
    }

    func stop() {
        guard isRunning else { return }
        pollTimer?.invalidate()
        pollTimer = nil
        updateObservation()
        AppLog.log(.input, "Keep-awake polling stopped")
    }

    /// For input the app takes itself, such as a click on its icon.
    func noteUserActivity() {
        recordUserActivity(at: system.uptime())
    }

    func poll() {
        let trusted = system.isTrusted()
        if trusted != accessibilityAvailable {
            accessibilityAvailable = trusted
            AppLog.log(.accessibility, trusted
                ? "Accessibility access granted; keep-awake events enabled"
                : "Accessibility access missing; keep-awake events disabled")
            accessibilityChanged?()
        }

        checkSystemIdleClock()

        let now = system.uptime()
        let idleSeconds = max(0, now - lastUserActivity)
        idleTimeChanged?(idleSeconds)

        guard trusted, now - lastActivity >= eventInterval else { return }
        guard let location = system.postStationaryMouseMove() else {
            // The next poll tries again.
            if !hasReportedPostFailure {
                hasReportedPostFailure = true
                AppLog.log(.input, "Could not post the keep-awake mouse event")
            }
            return
        }
        hasReportedPostFailure = false
        lastActivity = system.uptime()
        AppLog.log(.input, "Posted stationary keep-awake mouse event at "
            + "(\(Int(location.x)), \(Int(location.y))) after \(Int(idleSeconds)) s of genuine inactivity")
    }

    /// Without Accessibility access the event monitors don't see the keyboard. The system's idle clock
    /// does, and no keep-awake events are posted then to mislead it.
    func checkSystemIdleClock() {
        guard !system.isTrusted() else { return }
        let observedActivity = system.uptime() - system.idleSeconds()
        if observedActivity > lastActivity + Self.idleClockSlack {
            recordUserActivity(at: observedActivity)
        }
    }

    static func isUserInput(_ event: NSEvent) -> Bool {
        if event.type == .systemDefined {
            return event.subtype.rawValue == mediaKeySubtype
        }
        return event.cgEvent?.getIntegerValueField(.eventSourceUserData) != syntheticEventMarker
    }

    static func postStationaryMouseMove() -> CGPoint? {
        guard let event = makeStationaryMouseMove() else { return nil }
        event.post(tap: .cghidEventTap)
        return event.location
    }

    static func makeStationaryMouseMove() -> CGEvent? {
        guard let location = CGEvent(source: nil)?.location,
              let event = CGEvent(
                mouseEventSource: CGEventSource(stateID: .hidSystemState),
                mouseType: .mouseMoved,
                mouseCursorPosition: location,
                mouseButton: .left
              ) else { return nil }
        event.setIntegerValueField(.eventSourceUserData, value: syntheticEventMarker)
        return event
    }

    private func updateObservation() {
        if isRunning || isAwaitingInput {
            installEventMonitors()
        } else {
            eventMonitors.forEach(NSEvent.removeMonitor)
            eventMonitors = []
        }

        fallbackTimer?.invalidate()
        fallbackTimer = nil
        if isAwaitingInput, !system.isTrusted() {
            fallbackTimer = .onMain(after: 0.25, repeats: true, tolerance: 0.05) { [weak self] in
                self?.checkSystemIdleClock()
            }
        }
    }

    private func installEventMonitors() {
        guard eventMonitors.isEmpty else { return }
        let global = NSEvent.addGlobalMonitorForEvents(matching: Self.monitoredEvents) { [weak self] event in
            self?.handle(event)
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: Self.monitoredEvents) { [weak self] event in
            self?.handle(event)
            return event
        }
        eventMonitors = [global, local].compactMap { $0 }
    }

    private func handle(_ event: NSEvent) {
        guard Self.isUserInput(event) else { return }
        recordUserActivity(at: system.uptime())
    }

    private func recordUserActivity(at uptime: TimeInterval) {
        let idleBefore = uptime - lastUserActivity
        // While input isn't observed, the time since the last of it isn't known.
        if isObservingInput, idleBefore >= Self.loggedIdleThreshold {
            AppLog.log(.input, "Genuine user input after \(Int(idleBefore)) s idle")
        }
        lastUserActivity = uptime
        lastActivity = uptime
        userDidInteract?()
    }
}
