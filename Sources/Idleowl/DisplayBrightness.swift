import AppKit
import IOKit.graphics

/// The displays' brightness, from 0 to 1.
protocol DisplayBrightness: AnyObject {
    /// The displays that are on.
    func displayIDs() -> [CGDirectDisplayID]
    func brightness(of displayID: CGDirectDisplayID) -> Float?
    /// Says whether the display took it.
    func setBrightness(_ brightness: Float, of displayID: CGDirectDisplayID) -> Bool
}

/// The real displays. macOS has no public way to control their brightness, so this uses
/// DisplayServices, and IOKit for displays that don't answer to it.
final class SystemDisplayBrightness: DisplayBrightness {
    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias GetServicePort = @convention(c) (CGDirectDisplayID) -> io_service_t

    private let getBrightness: GetBrightness?
    private let setBrightness: SetBrightness?
    private let getServicePort: GetServicePort?

    init() {
        // Both stay loaded for as long as the app runs.
        let displayServices = dlopen(
            "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY
        )
        let coreGraphics = dlopen(
            "/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY
        )
        getBrightness = Self.function("DisplayServicesGetBrightness", in: displayServices)
        setBrightness = Self.function("DisplayServicesSetBrightness", in: displayServices)
        getServicePort = Self.function("CGDisplayIOServicePort", in: coreGraphics)
    }

    func displayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &displays, &count) == .success else { return [] }
        // A sleeping display's brightness isn't the one to go back to.
        return displays.prefix(Int(count)).filter { CGDisplayIsAsleep($0) == 0 }
    }

    func brightness(of displayID: CGDirectDisplayID) -> Float? {
        var value: Float = 0
        if let getBrightness, getBrightness(displayID, &value) == 0 {
            return value
        }
        guard let service = servicePort(of: displayID),
              IODisplayGetFloatParameter(service, 0, kIODisplayBrightnessKey as CFString, &value)
                == kIOReturnSuccess else { return nil }
        return value
    }

    func setBrightness(_ brightness: Float, of displayID: CGDirectDisplayID) -> Bool {
        if let setBrightness, setBrightness(displayID, brightness) == 0 {
            return true
        }
        guard let service = servicePort(of: displayID) else { return false }
        return IODisplaySetFloatParameter(service, 0, kIODisplayBrightnessKey as CFString, brightness)
            == kIOReturnSuccess
    }

    private func servicePort(of displayID: CGDirectDisplayID) -> io_service_t? {
        guard let service = getServicePort?(displayID), service != 0 else { return nil }
        return service
    }

    private static func function<Function>(_ name: String, in library: UnsafeMutableRawPointer?) -> Function? {
        guard let library, let symbol = dlsym(library, name) else { return nil }
        return unsafeBitCast(symbol, to: Function.self)
    }
}

/// Brightness kept in memory, for the end-to-end tests.
final class SimulatedDisplayBrightness: DisplayBrightness {
    private var values: [CGDirectDisplayID: Float] = [:]

    func displayIDs() -> [CGDirectDisplayID] {
        NSScreen.screens.compactMap(\.displayID)
    }

    func brightness(of displayID: CGDirectDisplayID) -> Float? {
        values[displayID] ?? 0.8
    }

    func setBrightness(_ brightness: Float, of displayID: CGDirectDisplayID) -> Bool {
        values[displayID] = brightness
        DebugSupport.log("simulated brightness \(Double(brightness).percentText)")
        return true
    }
}

/// Dims displays, and gives each its own brightness back.
final class DisplayDimmer {
    private let displays: any DisplayBrightness
    /// What each dimmed display goes back to.
    private(set) var remembered: [CGDirectDisplayID: Float] = [:]
    /// The same for displays that couldn't be restored, such as one unplugged while dimmed.
    private var unrestored: [CGDirectDisplayID: Float] = [:]

    init(displays: any DisplayBrightness) {
        self.displays = displays
    }

    var isDimmed: Bool { !remembered.isEmpty }

    /// Dims the displays that aren't yet, never making one brighter. Says whether any is dimmed.
    @discardableResult
    func dim(to target: Float) -> Bool {
        retryRestoring()
        for displayID in displays.displayIDs() where remembered[displayID] == nil {
            guard let brightness = displays.brightness(of: displayID),
                  displays.setBrightness(min(target, brightness), of: displayID) else { continue }
            remembered[displayID] = brightness
        }
        return isDimmed
    }

    /// Changes how far the dimmed displays are dimmed.
    func update(to target: Float) {
        for (displayID, brightness) in remembered {
            _ = displays.setBrightness(min(target, brightness), of: displayID)
        }
    }

    /// Returns how many displays have their brightness back.
    @discardableResult
    func restore() -> Int {
        let dimmed = remembered
        remembered = [:]
        let failed = dimmed.filter { !displays.setBrightness($0.value, of: $0.key) }
        unrestored.merge(failed) { _, latest in latest }
        return dimmed.count - failed.count
    }

    /// Tries again with the displays `restore` failed for. Returns how many have their brightness back.
    @discardableResult
    func retryRestoring() -> Int {
        let connected = Set(displays.displayIDs())
        let restored = unrestored.filter {
            connected.contains($0.key) && displays.setBrightness($0.value, of: $0.key)
        }
        restored.keys.forEach { unrestored[$0] = nil }
        return restored.count
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

extension Double {
    /// 0.3 as "30%".
    var percentText: String { "\(Int((self * 100).rounded()))%" }
}
