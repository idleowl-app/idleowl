import Foundation

extension Timer {
    /// Runs `action` on the main thread after `interval`, or every `interval`, also while a menu, a
    /// control or an alert tracks events.
    static func onMain(
        after interval: TimeInterval,
        repeats: Bool = false,
        tolerance: TimeInterval = 0,
        _ action: @escaping @MainActor () -> Void
    ) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: repeats) { _ in
            MainActor.assumeIsolated(action)
        }
        timer.tolerance = tolerance
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}
