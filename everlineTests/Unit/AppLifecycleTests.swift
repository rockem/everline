import AppKit
@testable import everline
import XCTest

final class AppLifecycleTests: XCTestCase {
    private let center = NotificationCenter()
    private let workspaceCenter = NotificationCenter()
    private var lifecycle: AppLifecycle!
    private var active = true
    private var leavings = 0
    private var returnings = 0
    private var dateChanges = 0

    override func setUp() {
        lifecycle = AppLifecycle(center: center, workspaceCenter: workspaceCenter, isActive: { [self] in active })
        lifecycle.whenLeaving { [self] in leavings += 1 }
        lifecycle.whenReturning { [self] in returnings += 1 }
        lifecycle.whenDateChanged { [self] in dateChanges += 1 }
    }

    func testDispatchLeaving() {
        var second = 0
        lifecycle.whenLeaving { second += 1 }

        lifecycle.leaving()

        XCTAssertEqual([leavings, second], [1, 1])
    }

    func testQuittingIsLeaving() {
        center.post(name: NSApplication.willTerminateNotification, object: nil)

        XCTAssertEqual(leavings, 1)
    }

    func testClosingAWindowIsLeaving() {
        center.post(name: NSWindow.willCloseNotification, object: nil)

        XCTAssertEqual(leavings, 1)
    }

    func testResigningActiveIsLeaving() {
        center.post(name: NSApplication.didResignActiveNotification, object: nil)

        XCTAssertEqual(leavings, 1)
    }

    func testSleepIsLeaving() {
        workspaceCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        workspaceCenter.post(name: NSWorkspace.screensDidSleepNotification, object: nil)

        XCTAssertEqual(leavings, 2)
    }

    func testBecomingActiveIsReturning() {
        center.post(name: NSApplication.didBecomeActiveNotification, object: nil)

        XCTAssertEqual(returnings, 1)
    }

    func testWakingIsReturningWhenEverlineIsActive() {
        workspaceCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
        workspaceCenter.post(name: NSWorkspace.screensDidWakeNotification, object: nil)

        XCTAssertEqual(returnings, 2)
    }

    func testWakingWhileAnotherAppIsInFrontIsNotReturning() {
        active = false

        workspaceCenter.post(name: NSWorkspace.didWakeNotification, object: nil)

        XCTAssertEqual(returnings, 0)
    }

    func testTheDateChangingIsTold() {
        center.post(name: .NSCalendarDayChanged, object: nil)

        XCTAssertEqual(dateChanges, 1)
    }
}
