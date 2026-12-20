@testable import everline
import XCTest

@MainActor
final class NotebookTests: XCTestCase {
    private var store: FakeNoteStore!
    private let today = Day(2026, 10, 28)
    private lazy var now = today
    private var midnightAfterNextRead = false
    private let lifecycle = AppLifecycle(center: NotificationCenter(), workspaceCenter: NotificationCenter())
    /// The notebook owns the persistor; tests keep it alive, and keep the model they drive and read.
    private var notebook: Notebook!
    private var model: NoteRangeModel!

    override func setUp() {
        store = FakeNoteStore()
    }

    func testOpensWithSavedNotes() {
        store.notes = [today: "saved"]

        makeNotebook()

        XCTAssertEqual(model.text, "saved")
    }

    func testTheAppCanReportLeavingAndReturning() {
        makeNotebook()
        model.text = "typed"
        model.select(Day(2026, 10, 27))

        notebook.leaving()
        now = Day(2026, 11, 3)
        notebook.returning()

        XCTAssertEqual(store.notes[today], "typed")
        XCTAssertEqual(model.selected, now)
    }

    private func makeNotebook() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let dayCalendar = DayCalendar(calendar)
        model = NoteRangeModel(today: today, calendar: dayCalendar)
        notebook = Notebook(
            model: model,
            store: store,
            clock: { [unowned self] in
                let current = now
                if midnightAfterNextRead { now = Day(2026, 10, 29) }
                return current
            },
            scheduler: ManualScheduler(),
            lifecycle: lifecycle
        )
    }

    func testMidnightInUseMovesTodayButNotTheSelection() {
        makeNotebook()

        now = Day(2026, 10, 29)
        lifecycle.dateChanged()

        XCTAssertEqual(model.today, Day(2026, 10, 29))
        XCTAssertEqual(model.selected, today)
    }

    func testReturningOnALaterDayOpensThatDay() {
        makeNotebook()
        model.select(Day(2026, 10, 27))

        lifecycle.leaving()
        now = Day(2026, 11, 3)
        lifecycle.returning()

        XCTAssertEqual(model.today, now)
        XCTAssertEqual(model.selected, now)
        XCTAssertEqual(model.range, Day(2026, 11, 2) ... Day(2026, 11, 8))
    }

    func testReturningOnTheSameDayChangesNothing() {
        makeNotebook()
        model.select(Day(2026, 10, 27))

        lifecycle.leaving()
        lifecycle.returning()

        XCTAssertEqual(model.selected, Day(2026, 10, 27))
    }

    func testMidnightBeforeTheWakeStillOpensTheNewDay() {
        makeNotebook()
        lifecycle.leaving()

        now = Day(2026, 10, 29)
        lifecycle.dateChanged()
        lifecycle.returning()

        XCTAssertEqual(model.selected, now)
    }

    func testSleepingAfterLeavingKeepsTheDayYouLeftOn() {
        makeNotebook()
        lifecycle.leaving()

        now = Day(2026, 10, 29)
        lifecycle.leaving()
        lifecycle.returning()

        XCTAssertEqual(model.selected, now)
    }

    func testMidnightDuringTheReturnIsNotHalfApplied() {
        makeNotebook()
        model.select(Day(2026, 10, 27))
        lifecycle.leaving()

        midnightAfterNextRead = true
        lifecycle.returning()

        XCTAssertEqual(model.selected, Day(2026, 10, 27))
    }

    func testReturningTwiceOpensTheNewDayOnce() {
        makeNotebook()
        lifecycle.leaving()
        now = Day(2026, 10, 29)
        lifecycle.returning()
        model.select(Day(2026, 10, 27))

        lifecycle.returning()

        XCTAssertEqual(model.selected, Day(2026, 10, 27))
    }

    func testLeavingStillSavesUnsavedText() {
        makeNotebook()
        model.text = "typed"

        lifecycle.leaving()

        XCTAssertEqual(store.notes[today], "typed")
    }
}
