import AppKit
import CoreGraphics
import Darwin
import IOKit.graphics

final class DisplayDimmingController {
    private enum DefaultsKey {
        static let enabled = "displayDimmingEnabled"
        static let delayMinutes = "displayDimmingDelayMinutes"
        static let brightness = "displayDimmingBrightness"
    }

    static let availableDelayMinutes = [1, 2, 5, 10, 15, 30, 60]

    private let defaults: UserDefaults
    private let brightnessController = DisplayBrightnessController()
    private let displayActivityMonitor = DisplayActivityMonitor()
    private var isNoSleepActive = false
    private var isPreviewing = false
    private var currentDisplayActivity: DisplayActivity?
    private var displayActivityEndedAt: TimeInterval?
    private var hasLoggedDimFailure = false
    private var previewTimer: Timer?
    private var previewFailure: (() -> Void)?
    var dimmedStateChanged: ((Bool) -> Void)?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            DefaultsKey.enabled: false,
            DefaultsKey.delayMinutes: 10,
            DefaultsKey.brightness: 0.30
        ])
    }

    var isEnabled: Bool {
        get { defaults.bool(forKey: DefaultsKey.enabled) }
        set {
            defaults.set(newValue, forKey: DefaultsKey.enabled)
            AppLog.log(.settings, "Display dimming \(newValue ? "enabled" : "disabled")")
            if !newValue { restore(reason: "dimming disabled") }
        }
    }

    var delayMinutes: Int {
        get { defaults.integer(forKey: DefaultsKey.delayMinutes) }
        set {
            defaults.set(newValue, forKey: DefaultsKey.delayMinutes)
            AppLog.log(.settings, "Dimming delay set to \(newValue) min")
        }
    }

    var settingsSummary: String {
        "dimming \(isEnabled ? "enabled" : "disabled"), "
            + "delay \(delayMinutes) min, "
            + "dim brightness \(Int((dimBrightness * 100).rounded()))%"
    }

    var dimBrightness: Double {
        get { defaults.double(forKey: DefaultsKey.brightness) }
        set {
            let brightness = min(max(newValue, 0.01), 1)
            defaults.set(brightness, forKey: DefaultsKey.brightness)
            brightnessController.updateDimmedBrightness(Float(brightness))
        }
    }

    var isDimmed: Bool {
        brightnessController.isDimmed
    }

    func setNoSleepActive(_ active: Bool) {
        isNoSleepActive = active
        if !active { restore(reason: "Idleless turned off") }
    }

    func evaluate(idleSeconds: TimeInterval) {
        guard !isPreviewing, previewTimer == nil else { return }
        guard isNoSleepActive, isEnabled else {
            restore(reason: "dimming not active")
            return
        }

        let now = ProcessInfo.processInfo.systemUptime
        let displayActivity = displayActivityMonitor.currentDisplayActivity()
        if displayActivity != currentDisplayActivity {
            switch (currentDisplayActivity, displayActivity) {
            case (nil, let began?):
                AppLog.log(.displayActivity, "Display activity began: \(began); dimming suspended")
            case (.some, let changed?):
                AppLog.log(.displayActivity, "Display activity changed: \(changed)")
            case (.some, nil):
                AppLog.log(.displayActivity, "Display activity ended; full dimming delay restarts")
                displayActivityEndedAt = now
            case (nil, nil):
                break
            }
            currentDisplayActivity = displayActivity
        }

        if displayActivity != nil {
            displayActivityEndedAt = nil
            restore(reason: "display activity")
            return
        }

        let idleSinceDisplayActivity = displayActivityEndedAt.map { max(0, now - $0) }
        let effectiveIdleSeconds = min(idleSeconds, idleSinceDisplayActivity ?? idleSeconds)
        let delay = TimeInterval(delayMinutes) * DebugSupport.secondsPerMinute
        guard effectiveIdleSeconds >= delay, !isDimmed else { return }

        AppLog.log(.dimming, "Dimming: idle \(Int(effectiveIdleSeconds)) s ≥ delay \(Int(delay)) s "
            + "(input idle \(Int(idleSeconds)) s)")
        dim()
    }

    func userDidInteract() {
        if previewTimer != nil {
            schedulePreviewTimer()
            return
        }
        restore(reason: "user input")
    }

    func preview(after delay: TimeInterval = 1.5, onFailure: @escaping () -> Void) {
        AppLog.log(.dimming, "Preview requested; dimming in \(delay) s without input")
        previewFailure = onFailure
        schedulePreviewTimer(after: delay)
    }

    func restore(reason: String) {
        if previewTimer != nil {
            AppLog.log(.dimming, "Preview cancelled (\(reason))")
        }
        previewTimer?.invalidate()
        previewTimer = nil
        previewFailure = nil
        isPreviewing = false
        hasLoggedDimFailure = false
        let wasDimmed = isDimmed
        let displayCount = brightnessController.rememberedBrightness.count
        brightnessController.restore()
        if wasDimmed {
            AppLog.log(.dimming, "Restored brightness on \(displayCount) display(s) (\(reason))")
            dimmedStateChanged?(false)
        }
    }

    @discardableResult
    private func dim() -> Bool {
        let wasDimmed = isDimmed
        let didDim = brightnessController.dim(to: Float(dimBrightness))
        if didDim && !wasDimmed {
            let remembered = brightnessController.rememberedBrightness
                .map { "display \($0.key): \(Int(($0.value * 100).rounded()))%" }
                .sorted()
                .joined(separator: ", ")
            AppLog.log(.dimming, "Dimmed \(brightnessController.rememberedBrightness.count) display(s) "
                + "to \(Int((dimBrightness * 100).rounded()))% (remembered: \(remembered))")
        } else if !didDim, !hasLoggedDimFailure {
            hasLoggedDimFailure = true
            AppLog.log(.dimming, "Could not dim: no display accepted a brightness change")
        }
        if didDim && !wasDimmed {
            dimmedStateChanged?(true)
        }
        return didDim
    }

    private func schedulePreviewTimer(after delay: TimeInterval = 1.5) {
        previewTimer?.invalidate()

        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.previewTimer = nil

            let didDim = self.dim()
            self.isPreviewing = didDim
            if !didDim {
                AppLog.log(.dimming, "Preview failed: no controllable display")
                let failure = self.previewFailure
                self.previewFailure = nil
                failure?()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        previewTimer = timer
    }
}

private final class DisplayBrightnessController {
    private typealias GetBrightness = @convention(c) (
        CGDirectDisplayID,
        UnsafeMutablePointer<Float>
    ) -> Int32
    private typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias DisplayIOServicePort = @convention(c) (CGDirectDisplayID) -> io_service_t

    private let displayServicesHandle: UnsafeMutableRawPointer?
    private let coreGraphicsHandle: UnsafeMutableRawPointer?
    private let getDisplayServicesBrightness: GetBrightness?
    private let setDisplayServicesBrightness: SetBrightness?
    private let displayIOServicePort: DisplayIOServicePort?
    private var originalBrightness: [CGDirectDisplayID: Float] = [:]
    /// Each display's brightness in an end-to-end test, or nil to control the real ones.
    private var simulatedBrightness: [CGDirectDisplayID: Float]? =
        DebugSupport.simulatesBrightness ? [:] : nil

    init() {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        displayServicesHandle = dlopen(path, RTLD_LAZY)
        coreGraphicsHandle = dlopen(
            "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics",
            RTLD_LAZY
        )

        if let displayServicesHandle,
           let symbol = dlsym(displayServicesHandle, "DisplayServicesGetBrightness") {
            getDisplayServicesBrightness = unsafeBitCast(symbol, to: GetBrightness.self)
        } else {
            getDisplayServicesBrightness = nil
        }

        if let displayServicesHandle,
           let symbol = dlsym(displayServicesHandle, "DisplayServicesSetBrightness") {
            setDisplayServicesBrightness = unsafeBitCast(symbol, to: SetBrightness.self)
        } else {
            setDisplayServicesBrightness = nil
        }

        if let coreGraphicsHandle,
           let symbol = dlsym(coreGraphicsHandle, "CGDisplayIOServicePort") {
            displayIOServicePort = unsafeBitCast(symbol, to: DisplayIOServicePort.self)
        } else {
            displayIOServicePort = nil
        }
    }

    deinit {
        restore()
        if let displayServicesHandle { dlclose(displayServicesHandle) }
        if let coreGraphicsHandle { dlclose(coreGraphicsHandle) }
    }

    var isDimmed: Bool {
        !originalBrightness.isEmpty
    }

    var rememberedBrightness: [CGDirectDisplayID: Float] {
        originalBrightness
    }

    @discardableResult
    func dim(to targetBrightness: Float) -> Bool {
        guard !isDimmed else { return true }

        for displayID in activeDisplayIDs() {
            guard let brightness = brightness(for: displayID),
                  setBrightness(targetBrightness, for: displayID) else { continue }
            originalBrightness[displayID] = brightness
        }
        return isDimmed
    }

    func updateDimmedBrightness(_ brightness: Float) {
        guard isDimmed else { return }
        for displayID in originalBrightness.keys {
            _ = setBrightness(brightness, for: displayID)
        }
    }

    func restore() {
        guard isDimmed else { return }
        let capturedBrightness = originalBrightness
        originalBrightness.removeAll()
        for (displayID, brightness) in capturedBrightness {
            _ = setBrightness(brightness, for: displayID)
        }
    }

    private func activeDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }

        var displays = Array(repeating: CGDirectDisplayID(), count: Int(count))
        guard CGGetActiveDisplayList(count, &displays, &count) == .success else { return [] }
        return Array(displays.prefix(Int(count)))
    }

    private func brightness(for displayID: CGDirectDisplayID) -> Float? {
        if let simulatedBrightness { return simulatedBrightness[displayID] ?? 0.8 }

        var value: Float = 0
        if let getDisplayServicesBrightness,
           getDisplayServicesBrightness(displayID, &value) == 0 {
            return value
        }

        guard let displayIOServicePort else { return nil }
        let service = displayIOServicePort(displayID)
        guard service != 0,
              IODisplayGetFloatParameter(
                service,
                0,
                kIODisplayBrightnessKey as CFString,
                &value
              ) == kIOReturnSuccess else { return nil }
        return value
    }

    @discardableResult
    private func setBrightness(_ brightness: Float, for displayID: CGDirectDisplayID) -> Bool {
        if simulatedBrightness != nil {
            simulatedBrightness?[displayID] = brightness
            DebugSupport.log("simulated brightness \(Int((brightness * 100).rounded()))%")
            return true
        }

        if let setDisplayServicesBrightness,
           setDisplayServicesBrightness(displayID, brightness) == 0 {
            return true
        }

        guard let displayIOServicePort else { return false }
        let service = displayIOServicePort(displayID)
        guard service != 0 else { return false }
        return IODisplaySetFloatParameter(
            service,
            0,
            kIODisplayBrightnessKey as CFString,
            brightness
        ) == kIOReturnSuccess
    }
}
