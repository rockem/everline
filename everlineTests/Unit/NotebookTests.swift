@testable import everline
import XCTest

@MainActor
final class NotebookTests: XCTestCase {
    private var store: FakeNoteStore!
    private let today = Day(2026, 10, 28)
    private lazy var now = today
    private let lifecycle = AppLifecycle(center: NotificationCenter(), workspaceCenter: NotificationCenter())
    /// The notebook owns the model and persistor; tests keep it alive.
    private var keeper: Notebook?

    override func setUp() {
        store = FakeNoteStore()
    }

    func testOpensWithSavedNotes() {
        store.notes = [today: "saved"]

        let notebook = makeNotebook()

        XCTAssertEqual(notebook.model.text, "saved")
    }

    func testTheAppCanReportLeavingAndReturning() {
        let notebook = makeNotebook()
        notebook.model.text = "typed"
        notebook.model.select(Day(2026, 10, 27))

        notebook.leaving()
        now = Day(2026, 11, 3)
        notebook.returning()

        XCTAssertEqual(store.notes[today], "typed")
        XCTAssertEqual(notebook.model.selected, now)
    }

    private func makeNotebook() -> Notebook {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let notebook = Notebook(
            store: store,
            clock: { [unowned self] in now },
            calendar: DayCalendar(calendar),
            scheduler: ManualScheduler(),
            lifecycle: lifecycle
        )
        keeper = notebook
        return notebook
    }

    func testMidnightInUseMovesTodayButNotTheSelection() {
        let notebook = makeNotebook()

        now = Day(2026, 10, 29)
        lifecycle.dateChanged()

        XCTAssertEqual(notebook.model.today, Day(2026, 10, 29))
        XCTAssertEqual(notebook.model.selected, today)
    }

    func testReturningOnALaterDayOpensThatDay() {
        let notebook = makeNotebook()
        notebook.model.select(Day(2026, 10, 27))

        lifecycle.leaving()
        now = Day(2026, 11, 3)
        lifecycle.returning()

        XCTAssertEqual(notebook.model.today, now)
        XCTAssertEqual(notebook.model.selected, now)
        XCTAssertEqual(notebook.model.range, Day(2026, 11, 2) ... Day(2026, 11, 8))
    }

    func testReturningOnTheSameDayChangesNothing() {
        let notebook = makeNotebook()
        notebook.model.select(Day(2026, 10, 27))

        lifecycle.leaving()
        lifecycle.returning()

        XCTAssertEqual(notebook.model.selected, Day(2026, 10, 27))
    }

    func testMidnightBeforeTheWakeStillOpensTheNewDay() {
        let notebook = makeNotebook()
        lifecycle.leaving()

        now = Day(2026, 10, 29)
        lifecycle.dateChanged()
        lifecycle.returning()

        XCTAssertEqual(notebook.model.selected, now)
    }

    func testSleepingAfterLeavingKeepsTheDayYouLeftOn() {
        let notebook = makeNotebook()
        lifecycle.leaving()

        now = Day(2026, 10, 29)
        lifecycle.leaving()
        lifecycle.returning()

        XCTAssertEqual(notebook.model.selected, now)
    }

    func testReturningTwiceOpensTheNewDayOnce() {
        let notebook = makeNotebook()
        lifecycle.leaving()
        now = Day(2026, 10, 29)
        lifecycle.returning()
        notebook.model.select(Day(2026, 10, 27))

        lifecycle.returning()

        XCTAssertEqual(notebook.model.selected, Day(2026, 10, 27))
    }

    func testLeavingStillSavesUnsavedText() {
        let notebook = makeNotebook()
        notebook.model.text = "typed"

        lifecycle.leaving()

        XCTAssertEqual(store.notes[today], "typed")
    }
}
