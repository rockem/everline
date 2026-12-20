import Foundation

/// Runs work later. Tests swap in a clock they move by hand.
protocol Scheduler {
    func after(_ seconds: TimeInterval, run work: @escaping () -> Void) -> ScheduledWork
}

/// Work waiting to run that can still be cancelled.
protocol ScheduledWork {
    func cancel()
}

extension DispatchWorkItem: ScheduledWork {}

/// The real scheduler: runs the work on the main queue after the delay.
struct MainQueueScheduler: Scheduler {
    func after(_ seconds: TimeInterval, run work: @escaping () -> Void) -> ScheduledWork {
        let item = DispatchWorkItem(block: work)
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: item)
        return item
    }
}
