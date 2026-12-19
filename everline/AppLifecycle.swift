import Foundation
#if os(macOS)
    import AppKit
#endif

/// Tells its listeners when the app is leaving (about to quit, a window closing, losing focus, the machine going to
/// sleep, or on iOS the scene leaving `active`), when it is returning (the reverse), and when the calendar day
/// changed. On iOS the app reports leaving and returning itself, with `leaving()` and `returning()`. It says nothing
/// about what to do then.
final class AppLifecycle {
    private var leavingListeners: [() -> Void] = []
    private var returningListeners: [() -> Void] = []
    private var dateListeners: [() -> Void] = []
    private var observers: [(center: NotificationCenter, token: NSObjectProtocol)] = []

    /// `isActive` tells whether Everline is the frontmost app: waking up only counts as returning then (otherwise
    /// the app becoming active later reports it).
    init(
        center: NotificationCenter = .default,
        workspaceCenter: NotificationCenter = AppLifecycle.defaultWorkspaceCenter,
        isActive: @escaping () -> Bool = AppLifecycle.defaultIsActive
    ) {
        observe(.NSCalendarDayChanged, on: center) { [weak self] in self?.dateChanged() }
        #if os(macOS)
            let leaving: () -> Void = { [weak self] in self?.leaving() }
            observe(NSApplication.willTerminateNotification, on: center, leaving)
            observe(NSWindow.willCloseNotification, on: center, leaving)
            observe(NSApplication.didResignActiveNotification, on: center, leaving)
            observe(NSWorkspace.willSleepNotification, on: workspaceCenter, leaving)
            observe(NSWorkspace.screensDidSleepNotification, on: workspaceCenter, leaving)
            observe(NSApplication.didBecomeActiveNotification, on: center) { [weak self] in self?.returning() }
            let wake: () -> Void = { [weak self] in
                if isActive() { self?.returning() }
            }
            observe(NSWorkspace.didWakeNotification, on: workspaceCenter, wake)
            observe(NSWorkspace.screensDidWakeNotification, on: workspaceCenter, wake)
        #endif
    }

    deinit {
        observers.forEach { $0.center.removeObserver($0.token) }
    }

    /// Runs `action` on the main thread, synchronously when already there.
    private func observe(_ name: Notification.Name, on center: NotificationCenter, _ action: @escaping () -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: nil) { _ in
            if Thread.isMainThread { action() } else { DispatchQueue.main.async(execute: action) }
        }
        observers.append((center, token))
    }

    func whenLeaving(_ listener: @escaping () -> Void) {
        leavingListeners.append(listener)
    }

    func whenReturning(_ listener: @escaping () -> Void) {
        returningListeners.append(listener)
    }

    func whenDateChanged(_ listener: @escaping () -> Void) {
        dateListeners.append(listener)
    }

    func leaving() {
        leavingListeners.forEach { $0() }
    }

    func returning() {
        returningListeners.forEach { $0() }
    }

    func dateChanged() {
        dateListeners.forEach { $0() }
    }

    #if os(macOS)
        static var defaultWorkspaceCenter: NotificationCenter { NSWorkspace.shared.notificationCenter }
        static var defaultIsActive: () -> Bool { { NSApp.isActive } }
    #else
        static var defaultWorkspaceCenter: NotificationCenter { .default }
        static var defaultIsActive: () -> Bool { { true } }
    #endif
}
