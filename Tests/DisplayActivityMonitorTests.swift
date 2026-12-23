import Foundation
import IOKit.pwr_mgt

@main
private enum DisplayActivityMonitorTests {
    static func main() {
        let ownPID: pid_t = 100
        let displayType = kIOPMAssertionTypePreventUserIdleDisplaySleep as String
        let legacyDisplayType = kIOPMAssertionTypeNoDisplaySleep as String
        let systemType = kIOPMAssertionTypePreventUserIdleSystemSleep as String

        // Idleless's own assertion is ignored.
        precondition(first([
            100: [assertion(type: displayType, level: kIOPMAssertionLevelOn)]
        ], excludingPID: ownPID) == nil)

        // Assertions turned off (for example after a timeout) are ignored.
        precondition(first([
            200: [assertion(type: displayType, level: kIOPMAssertionLevelOff)]
        ], excludingPID: ownPID) == nil)

        // System-sleep assertions do not keep the display on.
        precondition(first([
            200: [assertion(type: systemType, level: kIOPMAssertionLevelOn)]
        ], excludingPID: ownPID) == nil)

        // Another process's display assertion counts.
        let match = first([
            100: [assertion(type: displayType, level: kIOPMAssertionLevelOn)],
            200: [assertion(type: displayType, level: kIOPMAssertionLevelOn, process: "QuickTime Player", name: "Playing video")]
        ], excludingPID: ownPID)
        precondition(match == DisplayActivity(
            processName: "QuickTime Player",
            pid: 200,
            assertionName: "Playing video",
            assertionType: displayType
        ))

        // Chrome and VLC request the legacy alias. powerd reports the alias in
        // AssertType and the canonical type in AssertionTrueType.
        let chrome = first([
            300: [assertion(
                type: legacyDisplayType,
                trueType: displayType,
                level: kIOPMAssertionLevelOn,
                process: "Google Chrome",
                name: "Video Wake Lock"
            )]
        ], excludingPID: ownPID)
        precondition(chrome?.processName == "Google Chrome")
        precondition(chrome?.assertionType == legacyDisplayType)
        precondition(chrome?.description == "Google Chrome (pid 300) NoDisplaySleepAssertion \"Video Wake Lock\"")

        // The alias is recognized even when powerd omits AssertionTrueType.
        precondition(first([
            300: [assertion(type: legacyDisplayType, level: kIOPMAssertionLevelOn)]
        ], excludingPID: ownPID) != nil)

        // A canonical AssertionTrueType is honored when AssertType is unfamiliar.
        precondition(first([
            300: [assertion(type: "SomeFutureAlias", trueType: displayType, level: kIOPMAssertionLevelOn)]
        ], excludingPID: ownPID) != nil)

        // A missing level is treated as on.
        precondition(first([
            300: [assertion(type: displayType, level: nil)]
        ], excludingPID: ownPID) != nil)

        // Of several, it's always the same one, or each look would log a change.
        let several = Dictionary(uniqueKeysWithValues: (300..<340).map {
            ($0, [assertion(type: displayType, level: kIOPMAssertionLevelOn)])
        })
        precondition(first(several, excludingPID: 300)?.pid == 301)

        print("DisplayActivityMonitorTests passed")
    }

    private static func assertion(
        type: String,
        trueType: String? = nil,
        level: Int?,
        process: String? = nil,
        name: String? = nil
    ) -> NSDictionary {
        let dictionary = NSMutableDictionary()
        dictionary[kIOPMAssertionTypeKey as String] = type
        if let trueType { dictionary["AssertionTrueType"] = trueType }
        if let level { dictionary[kIOPMAssertionLevelKey as String] = NSNumber(value: level) }
        if let process { dictionary["Process Name"] = process }
        if let name { dictionary[kIOPMAssertionNameKey as String] = name }
        return dictionary
    }

    private static func first(
        _ assertions: [Int: [NSDictionary]],
        excludingPID ownPID: pid_t
    ) -> DisplayActivity? {
        let dictionary = NSMutableDictionary()
        for (pid, processAssertions) in assertions {
            dictionary[NSNumber(value: pid)] = processAssertions
        }
        return DisplayActivityMonitor.firstActiveDisplayAssertion(
            dictionary,
            excludingPID: ownPID
        )
    }
}
