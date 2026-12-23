import Foundation
import IOKit.pwr_mgt

enum PowerAssertionError: LocalizedError {
    case creationFailed(IOReturn)

    var errorDescription: String? {
        switch self {
        case .creationFailed(let result):
            return "macOS refused the display-sleep assertion (IOKit error \(result))."
        }
    }
}

final class PowerAssertionController {
    private var assertionID: IOPMAssertionID = 0

    var isActive: Bool {
        assertionID != 0
    }

    func enable() throws {
        guard !isActive else { return }

        var newAssertionID: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Idleless mode is enabled" as CFString,
            &newAssertionID
        )

        guard result == kIOReturnSuccess else {
            AppLog.log(.power, "Display-sleep assertion failed (IOKit error \(result))")
            throw PowerAssertionError.creationFailed(result)
        }

        assertionID = newAssertionID
        AppLog.log(.power, "Display-sleep assertion created (id \(newAssertionID))")
    }

    func disable() {
        guard isActive else { return }
        IOPMAssertionRelease(assertionID)
        AppLog.log(.power, "Display-sleep assertion released (id \(assertionID))")
        assertionID = 0
    }

    deinit {
        disable()
    }
}
