import CoreGraphics
import Foundation

@main
private enum DisplayDimmingControllerTests {
    private final class FakeDisplays: DisplayBrightness {
        var connected: [CGDirectDisplayID: Float]
        /// An unplugged display keeps the brightness it had.
        var unplugged: [CGDirectDisplayID: Float] = [:]

        init(_ connected: [CGDirectDisplayID: Float]) { self.connected = connected }

        func displayIDs() -> [CGDirectDisplayID] { connected.keys.sorted() }
        func brightness(of displayID: CGDirectDisplayID) -> Float? { connected[displayID] }
        func setBrightness(_ brightness: Float, of displayID: CGDirectDisplayID) -> Bool {
            guard connected[displayID] != nil else { return false }
            connected[displayID] = brightness
            return true
        }

        func unplug(_ displayID: CGDirectDisplayID) {
            unplugged[displayID] = connected.removeValue(forKey: displayID)
        }
        func plugIn(_ displayID: CGDirectDisplayID) {
            connected[displayID] = unplugged.removeValue(forKey: displayID)
        }
    }

    private final class Fixture {
        let displays: FakeDisplays
        let defaults: UserDefaults
        var activity: DisplayActivity?
        var now: TimeInterval = 1000
        var dimmedStates: [Bool] = []
        var awaitingStates: [Bool] = []
        private(set) var dimming: DisplayDimmingController!

        init(_ brightness: [CGDirectDisplayID: Float] = [1: 0.8], settings: [String: Any] = [:]) {
            displays = FakeDisplays(brightness)
            let suite = "idleless-tests-\(UUID().uuidString)"
            defaults = UserDefaults(suiteName: suite)!
            // Only in memory: nothing is left behind.
            defaults.setVolatileDomain(
                ["displayDimmingEnabled": true, "displayDimmingDelayMinutes": 1].merging(settings) { $1 },
                forName: UserDefaults.argumentDomain
            )
            dimming = DisplayDimmingController(
                defaults: defaults,
                displays: displays,
                currentActivity: { [unowned self] in activity },
                uptime: { [unowned self] in now }
            )
            dimming.dimmedStateChanged = { [unowned self] in dimmedStates.append($0) }
            dimming.awaitingInputChanged = { [unowned self] in awaitingStates.append($0) }
            dimming.setNoSleepActive(true)
        }
    }

    static func main() {
        dimsAndRestores()
        dimsOnlyWhileOn()
        neverBrightens()
        ignoresUnusableSettings()
        waitsForDisplayActivity()
        followsDisplays()
        previews()
        print("DisplayDimmingControllerTests passed")
    }

    private static func dimsAndRestores() {
        let fixture = Fixture([1: 0.8, 2: 0.55])
        fixture.dimming.evaluate(idleSeconds: 59)
        precondition(!fixture.dimming.isDimmed)
        fixture.dimming.evaluate(idleSeconds: 60)
        fixture.dimming.evaluate(idleSeconds: 65)
        precondition(fixture.displays.connected == [1: 0.3, 2: 0.3])
        fixture.dimming.userDidInteract()
        precondition(fixture.displays.connected == [1: 0.8, 2: 0.55], "Each gets its own brightness back")
        precondition(fixture.dimmedStates == [true, false])
        precondition(fixture.awaitingStates == [true, false])

        fixture.dimming.evaluate(idleSeconds: 60)
        fixture.dimming.setNoSleepActive(false)
        precondition(fixture.displays.connected == [1: 0.8, 2: 0.55])
    }

    private static func dimsOnlyWhileOn() {
        let off = Fixture()
        off.dimming.setNoSleepActive(false)
        off.dimming.evaluate(idleSeconds: 600)
        precondition(!off.dimming.isDimmed)

        let disabled = Fixture(settings: ["displayDimmingEnabled": false])
        disabled.dimming.evaluate(idleSeconds: 600)
        precondition(!disabled.dimming.isDimmed)
    }

    private static func neverBrightens() {
        let fixture = Fixture([1: 0.1, 2: 0.8])
        fixture.dimming.evaluate(idleSeconds: 60)
        precondition(fixture.displays.connected == [1: 0.1, 2: 0.3])
        fixture.dimming.userDidInteract()
        precondition(fixture.displays.connected == [1: 0.1, 2: 0.8])
    }

    private static func ignoresUnusableSettings() {
        let fixture = Fixture(settings: ["displayDimmingDelayMinutes": 0, "displayDimmingBrightness": 0])
        precondition(fixture.dimming.delayMinutes == 10, "A delay of 0 would dim at once")
        precondition(fixture.dimming.dimBrightness == 0.01, "A brightness of 0 would turn the display black")
    }

    private static func waitsForDisplayActivity() {
        let fixture = Fixture()
        let video = DisplayActivity(processName: "Player", pid: 7, assertionName: "Video", assertionType: "Type")
        fixture.dimming.evaluate(idleSeconds: 60)
        fixture.activity = video
        fixture.dimming.evaluate(idleSeconds: 65)
        precondition(!fixture.dimming.isDimmed, "A video that starts restores the brightness")

        fixture.activity = nil
        fixture.dimming.evaluate(idleSeconds: 600)
        fixture.now += 59
        fixture.dimming.evaluate(idleSeconds: 659)
        precondition(!fixture.dimming.isDimmed, "Once it ends, the full delay starts again")
        fixture.now += 1
        fixture.dimming.evaluate(idleSeconds: 660)
        precondition(fixture.dimming.isDimmed)
    }

    private static func followsDisplays() {
        let fixture = Fixture([1: 0.8, 2: 0.6])
        fixture.dimming.evaluate(idleSeconds: 60)
        fixture.displays.connected[3] = 0.9
        fixture.dimming.displaysChanged()
        precondition(fixture.displays.connected[3] == 0.3, "One connected while dimmed is dimmed too")

        fixture.displays.unplug(2)
        fixture.dimming.userDidInteract()
        precondition(fixture.displays.connected == [1: 0.8, 3: 0.9])
        fixture.displays.plugIn(2)
        precondition(fixture.displays.connected[2] == 0.3)
        fixture.dimming.displaysChanged()
        precondition(fixture.displays.connected[2] == 0.6, "One unplugged while dimmed is restored once it's back")
    }

    private static func previews() {
        let fixture = Fixture(settings: ["displayDimmingEnabled": false])
        fixture.dimming.setNoSleepActive(false)
        fixture.dimming.preview { preconditionFailure("It can dim") }
        precondition(fixture.dimming.isAwaitingInput)
        fixture.dimming.userDidInteract()
        precondition(fixture.dimming.isAwaitingInput, "Input before it dims puts it off")
        fixture.dimming.showPreview()
        precondition(fixture.dimming.isDimmed)
        fixture.dimming.evaluate(idleSeconds: 0)
        precondition(fixture.dimming.isDimmed, "It stays until there's input")
        fixture.dimming.userDidInteract()
        precondition(!fixture.dimming.isDimmed && !fixture.dimming.isAwaitingInput)

        let none = Fixture([:])
        var failures = 0
        none.dimming.preview { failures += 1 }
        none.dimming.showPreview()
        precondition(failures == 1 && !none.dimming.isAwaitingInput)
    }
}
