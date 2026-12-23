import Foundation

/// Decides when the displays are dimmed, and when they get their brightness back.
final class DisplayDimmingController {
    private enum DefaultsKey {
        static let enabled = "displayDimmingEnabled"
        static let delayMinutes = "displayDimmingDelayMinutes"
        static let brightness = "displayDimmingBrightness"
    }

    static let availableDelayMinutes = [1, 2, 5, 10, 15, 30, 60]
    private static let defaultDelayMinutes = 10
    private static let brightnessRange = 0.01...1.0
    private static let previewDelay: TimeInterval = 1.5

    private let defaults: UserDefaults
    private let dimmer: DisplayDimmer
    private let currentActivity: () -> DisplayActivity?
    private let uptime: () -> TimeInterval

    private var isNoSleepActive = false
    private var isPreviewing = false
    private var displayActivity: DisplayActivity?
    private var displayActivityEndedAt: TimeInterval?
    private var hasReportedDimFailure = false
    private var previewTimer: Timer?
    private var previewFailure: (() -> Void)?

    var dimmedStateChanged: ((Bool) -> Void)?
    /// Called when `isAwaitingInput` changes.
    var awaitingInputChanged: ((Bool) -> Void)?

    init(
        defaults: UserDefaults,
        displays: any DisplayBrightness,
        currentActivity: @escaping () -> DisplayActivity?,
        uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.defaults = defaults
        dimmer = DisplayDimmer(displays: displays)
        self.currentActivity = currentActivity
        self.uptime = uptime
        defaults.register(defaults: [
            DefaultsKey.enabled: false,
            DefaultsKey.delayMinutes: Self.defaultDelayMinutes,
            DefaultsKey.brightness: 0.30
        ])
    }

    // MARK: - Settings

    var isEnabled: Bool {
        get { defaults.bool(forKey: DefaultsKey.enabled) }
        set {
            defaults.set(newValue, forKey: DefaultsKey.enabled)
            AppLog.log(.settings, "Display dimming \(newValue ? "enabled" : "disabled")")
            if !newValue { restore(reason: "dimming disabled") }
        }
    }

    var delayMinutes: Int {
        get {
            let minutes = defaults.integer(forKey: DefaultsKey.delayMinutes)
            return Self.availableDelayMinutes.contains(minutes) ? minutes : Self.defaultDelayMinutes
        }
        set {
            defaults.set(newValue, forKey: DefaultsKey.delayMinutes)
            AppLog.log(.settings, "Dimming delay set to \(newValue) min")
        }
    }

    /// Never 0, which would turn the displays black.
    var dimBrightness: Double {
        get { Self.clamped(defaults.double(forKey: DefaultsKey.brightness)) }
        set {
            let brightness = Self.clamped(newValue)
            defaults.set(brightness, forKey: DefaultsKey.brightness)
            dimmer.update(to: Float(brightness))
        }
    }

    var settingsSummary: String {
        "dimming \(isEnabled ? "enabled" : "disabled"), "
            + "delay \(delayMinutes) min, "
            + "dim brightness \(dimBrightness.percentText)"
    }

    private static func clamped(_ brightness: Double) -> Double {
        min(max(brightness, brightnessRange.lowerBound), brightnessRange.upperBound)
    }

    // MARK: - Dimming

    var isDimmed: Bool { dimmer.isDimmed }

    /// Whether the user's next input matters: it restores the brightness, or puts off a preview.
    private(set) var isAwaitingInput = false {
        didSet {
            if isAwaitingInput != oldValue { awaitingInputChanged?(isAwaitingInput) }
        }
    }

    func setNoSleepActive(_ active: Bool) {
        isNoSleepActive = active
        if !active {
            forgetDisplayActivity()
            restore(reason: "Idleless turned off")
        }
    }

    /// Dims once there has been no input, nor anything keeping the displays on, for the chosen delay.
    func evaluate(idleSeconds: TimeInterval) {
        guard !isPreviewing, previewTimer == nil else { return }
        guard isNoSleepActive, isEnabled else {
            forgetDisplayActivity()
            restore(reason: "dimming not active")
            return
        }

        updateDisplayActivity()
        guard displayActivity == nil else {
            restore(reason: "display activity")
            return
        }

        let sinceDisplayActivity = displayActivityEndedAt.map { max(0, uptime() - $0) }
        let effectiveIdleSeconds = min(idleSeconds, sinceDisplayActivity ?? idleSeconds)
        let delay = TimeInterval(delayMinutes) * DebugSupport.secondsPerMinute
        guard effectiveIdleSeconds >= delay, !isDimmed else { return }

        // It's tried again at each evaluation, but logged only the first time.
        if !hasReportedDimFailure {
            AppLog.log(.dimming, "Dimming: idle \(Int(effectiveIdleSeconds)) s ≥ delay \(Int(delay)) s "
                + "(input idle \(Int(idleSeconds)) s)")
        }
        dim()
    }

    func userDidInteract() {
        if previewTimer != nil {
            schedulePreview()
        } else {
            restore(reason: "user input")
        }
    }

    func preview(onFailure: @escaping () -> Void) {
        AppLog.log(.dimming, "Preview requested; dimming in \(Self.previewDelay) s without input")
        previewFailure = onFailure
        schedulePreview()
        isAwaitingInput = true
    }

    /// A display was connected, disconnected or changed.
    func displaysChanged() {
        if isDimmed {
            dimmer.dim(to: Float(dimBrightness))
        } else {
            let count = dimmer.retryRestoring()
            if count > 0 {
                AppLog.log(.dimming, "Restored brightness on \(count) display(s) (reconnected)")
            }
        }
    }

    func restore(reason: String) {
        if let previewTimer {
            AppLog.log(.dimming, "Preview cancelled (\(reason))")
            previewTimer.invalidate()
        }
        previewTimer = nil
        previewFailure = nil
        isPreviewing = false
        hasReportedDimFailure = false
        if isDimmed {
            let total = dimmer.remembered.count
            let restored = dimmer.restore()
            AppLog.log(.dimming, "Restored brightness on \(restored) display(s) (\(reason))")
            if restored < total {
                AppLog.log(.dimming, "Could not restore \(total - restored) display(s); "
                    + "trying again when they're back")
            }
            dimmedStateChanged?(false)
        }
        isAwaitingInput = false
    }

    private func dim() {
        guard dimmer.dim(to: Float(dimBrightness)) else {
            if !hasReportedDimFailure {
                hasReportedDimFailure = true
                AppLog.log(.dimming, "Could not dim: no display accepted a brightness change")
            }
            return
        }
        let remembered = dimmer.remembered
            .map { "display \($0.key): \(Double($0.value).percentText)" }
            .sorted()
            .joined(separator: ", ")
        AppLog.log(.dimming, "Dimmed \(dimmer.remembered.count) display(s) "
            + "to \(dimBrightness.percentText) (remembered: \(remembered))")
        isAwaitingInput = true
        dimmedStateChanged?(true)
    }

    private func schedulePreview() {
        previewTimer?.invalidate()
        previewTimer = .onMain(after: Self.previewDelay) { [weak self] in
            self?.showPreview()
        }
    }

    func showPreview() {
        previewTimer?.invalidate()
        previewTimer = nil
        let failure = previewFailure
        previewFailure = nil

        dim()
        isPreviewing = isDimmed
        isAwaitingInput = isDimmed
        if !isDimmed {
            AppLog.log(.dimming, "Preview failed: no controllable display")
            failure?()
        }
    }

    // MARK: - Display activity

    private func updateDisplayActivity() {
        let latest = currentActivity()
        guard latest != displayActivity else { return }
        switch (displayActivity, latest) {
        case (nil, let began?):
            AppLog.log(.displayActivity, "Display activity began: \(began); dimming suspended")
        case (_?, let changed?):
            AppLog.log(.displayActivity, "Display activity changed: \(changed)")
        case (_, nil):
            AppLog.log(.displayActivity, "Display activity ended; full dimming delay restarts")
            displayActivityEndedAt = uptime()
        }
        displayActivity = latest
    }

    /// Nothing looks for display activity while dimming is off, so what was last seen goes stale.
    private func forgetDisplayActivity() {
        displayActivity = nil
        displayActivityEndedAt = nil
    }
}
