import Foundation
import IOKit.pwr_mgt

/// An assertion held by another process that asks macOS to keep the display on.
struct DisplayActivity: Equatable, CustomStringConvertible {
    let processName: String
    let pid: pid_t
    let assertionName: String
    let assertionType: String

    var description: String {
        "\(processName) (pid \(pid)) \(assertionType) \"\(assertionName)\""
    }
}

final class DisplayActivityMonitor {
    /// powerd accepts several names for a display-sleep assertion. Chrome and
    /// VLC still request the legacy `NoDisplaySleepAssertion`; Safari, QuickTime
    /// Player, and most current apps request `PreventUserIdleDisplaySleep`.
    static let displayAssertionTypes: Set<String> = [
        kIOPMAssertionTypePreventUserIdleDisplaySleep as String,
        kIOPMAssertionTypeNoDisplaySleep as String
    ]

    /// Private key powerd adds with the canonical type after resolving aliases.
    private static let trueTypeKey = "AssertionTrueType"
    private static let processNameKey = "Process Name"

    private var hasReportedCopyFailure = false

    func currentDisplayActivity() -> DisplayActivity? {
        var unmanagedAssertions: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&unmanagedAssertions) == kIOReturnSuccess,
              let assertions = unmanagedAssertions?.takeRetainedValue() else {
            if !hasReportedCopyFailure {
                hasReportedCopyFailure = true
                AppLog.log(.displayActivity, "IOPMCopyAssertionsByProcess failed; display activity detection unavailable")
            }
            return nil
        }
        hasReportedCopyFailure = false

        return Self.firstActiveDisplayAssertion(
            assertions as NSDictionary,
            excludingPID: ProcessInfo.processInfo.processIdentifier
        )
    }

    static func firstActiveDisplayAssertion(
        _ assertionsByPID: NSDictionary,
        excludingPID ownPID: pid_t
    ) -> DisplayActivity? {
        let typeKey = kIOPMAssertionTypeKey as String
        let levelKey = kIOPMAssertionLevelKey as String
        let nameKey = kIOPMAssertionNameKey as String

        for (rawPID, rawAssertions) in assertionsByPID {
            guard let pid = rawPID as? NSNumber,
                  pid.int32Value != ownPID,
                  let assertions = rawAssertions as? [NSDictionary] else {
                continue
            }

            for assertion in assertions {
                let trueType = assertion[trueTypeKey] as? String
                let type = assertion[typeKey] as? String
                guard let matchedType = [trueType, type].compactMap({ $0 })
                    .first(where: displayAssertionTypes.contains) else {
                    continue
                }

                if let level = assertion[levelKey] as? NSNumber,
                   level.uint32Value != kIOPMAssertionLevelOn {
                    continue
                }

                return DisplayActivity(
                    processName: assertion[processNameKey] as? String ?? "unknown process",
                    pid: pid.int32Value,
                    assertionName: assertion[nameKey] as? String ?? "",
                    assertionType: type ?? matchedType
                )
            }
        }

        return nil
    }
}
