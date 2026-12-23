import AppKit

@main
private enum ActivityControllerTests {
    /// A clock, and what the app would see of macOS.
    private final class FakeSystem {
        var now: TimeInterval = 1000
        var lastInput: TimeInterval = 1000
        var isTrusted = true
        var canPost = true
        var posts = 0

        var system: ActivitySystem {
            ActivitySystem(
                uptime: { self.now },
                idleSeconds: { self.now - self.lastInput },
                isTrusted: { self.isTrusted },
                postStationaryMouseMove: {
                    guard self.canPost else { return nil }
                    self.posts += 1
                    self.lastInput = self.now // macOS takes it for input
                    return .zero
                }
            )
        }
    }

    /// Settings of its own, only in memory: nothing is left behind.
    private static func settings(intervalMinutes: Int? = nil) -> UserDefaults {
        let defaults = UserDefaults(suiteName: "idleless-tests-\(UUID().uuidString)")!
        choose(intervalMinutes, in: defaults)
        return defaults
    }

    private static func choose(_ intervalMinutes: Int?, in defaults: UserDefaults) {
        defaults.setVolatileDomain(
            intervalMinutes.map { ["keepAwakeIntervalMinutes": $0] } ?? [:],
            forName: UserDefaults.argumentDomain
        )
    }

    static func main() {
        postsWhileIdle()
        postsAfterTheChosenInterval()
        retriesAFailedPost()
        fallsBackToTheIdleClock()
        observesOnlyWhenNeeded()
        tellsItsOwnEventFromInput()
        print("ActivityControllerTests passed")
    }

    private static func postsWhileIdle() {
        let fake = FakeSystem()
        let activity = ActivityController(defaults: settings(), system: fake.system)
        var idle: TimeInterval = -1
        activity.idleTimeChanged = { idle = $0 }
        activity.start()
        precondition(idle == 0 && fake.posts == 0)

        fake.now += 239
        activity.poll()
        precondition(fake.posts == 0, "Not before four minutes")
        fake.now += 1
        activity.poll()
        precondition(fake.posts == 1)
        fake.now += 5
        activity.poll()
        precondition(fake.posts == 1 && idle == 245, "The event restarts its own timer, not the user's idle time")
        fake.now += 235
        activity.poll()
        precondition(fake.posts == 2)

        fake.now += 200
        activity.noteUserActivity()
        fake.now += 100
        activity.poll()
        precondition(fake.posts == 2 && idle == 100, "Input puts the event off")
        activity.stop()
    }

    private static func postsAfterTheChosenInterval() {
        let fake = FakeSystem()
        let defaults = settings(intervalMinutes: 2)
        let activity = ActivityController(defaults: defaults, system: fake.system)
        activity.start()
        fake.now += 119
        activity.poll()
        precondition(fake.posts == 0)
        fake.now += 1
        activity.poll()
        precondition(fake.posts == 1)

        choose(5, in: defaults)
        fake.now += 299
        activity.poll()
        precondition(fake.posts == 1, "A change counts at once, also while on")
        fake.now += 1
        activity.poll()
        precondition(fake.posts == 2)
        activity.stop()

        for unusable in [0, -1, 7] {
            choose(unusable, in: defaults)
            precondition(activity.intervalMinutes == 4, "Not one of the choices: the default")
        }
    }

    private static func retriesAFailedPost() {
        let fake = FakeSystem()
        let activity = ActivityController(defaults: settings(), system: fake.system)
        activity.start()
        fake.canPost = false
        fake.now += 240
        activity.poll()
        fake.canPost = true
        fake.now += 5
        activity.poll()
        precondition(fake.posts == 1, "The next poll tries again")
        activity.stop()
    }

    private static func fallsBackToTheIdleClock() {
        let fake = FakeSystem()
        let activity = ActivityController(defaults: settings(), system: fake.system)
        var interactions = 0
        activity.userDidInteract = { interactions += 1 }
        activity.start()
        fake.now += 240
        activity.poll()
        precondition(fake.posts == 1)

        fake.isTrusted = false
        fake.now += 5
        activity.poll()
        precondition(interactions == 0, "Access lost after a keep-awake event: the event wasn't the user's")

        fake.now += 5
        fake.lastInput = fake.now - 1
        activity.poll()
        precondition(interactions == 1, "Without access, the idle clock tells of input")
        fake.now += 300
        activity.poll()
        precondition(fake.posts == 1, "Nothing is posted without access")
        activity.stop()
    }

    private static func observesOnlyWhenNeeded() {
        let activity = ActivityController(defaults: settings(), system: FakeSystem().system)
        precondition(!activity.isObservingInput, "Off, Idleless doesn't watch the keyboard and mouse")
        activity.isAwaitingInput = true
        precondition(activity.isObservingInput)
        activity.start()
        activity.isAwaitingInput = false
        precondition(activity.isObservingInput)
        activity.stop()
        precondition(!activity.isObservingInput)
    }

    private static func tellsItsOwnEventFromInput() {
        guard let own = ActivityController.makeStationaryMouseMove(), let ownEvent = NSEvent(cgEvent: own) else {
            preconditionFailure("No keep-awake event")
        }
        precondition(!ActivityController.isUserInput(ownEvent))
        let other = CGEvent(
            mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: own.location, mouseButton: .left
        )!
        precondition(ActivityController.isUserInput(NSEvent(cgEvent: other)!))

        precondition(ActivityController.isUserInput(systemEvent(subtype: 8)), "A volume key is input")
        precondition(!ActivityController.isUserInput(systemEvent(subtype: 7)))
    }

    private static func systemEvent(subtype: Int16) -> NSEvent {
        NSEvent.otherEvent(
            with: .systemDefined, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, subtype: subtype, data1: 0, data2: 0
        )!
    }
}
