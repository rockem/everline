@testable import everline
import XCTest

final class WeekStripViewModelTests: XCTestCase {
    private var notes: NotesModel!
    private var observer: RecordingObserver!
    private var viewModel: WeekStripViewModel!

    override func setUp() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        calendar.timeZone = TimeZone(identifier: "UTC")!
        notes = NotesModel(today: Day(2026, 10, 28), calendar: DayCalendar(calendar))
        observer = RecordingObserver()
        notes.observer = observer
        observer.events = []
        viewModel = WeekStripViewModel(notes: notes)
    }

    func testStartsOnTheWeekOfTheSelectedDay() {
        XCTAssertEqual(viewModel.range, Day(2026, 10, 26) ... Day(2026, 11, 1))
        XCTAssertEqual(viewModel.weekDays.count, 7)
        XCTAssertEqual(viewModel.weekDays.first, Day(2026, 10, 26))
        XCTAssertTrue(viewModel.weekDays.contains(notes.selected))
    }

    func testShowingTellsTheModelWhichDaysItNeeds() {
        viewModel.show()

        XCTAssertEqual(observer.events, [.wanted(Day(2026, 10, 26), Day(2026, 11, 1))])
    }

    func testPagingMovesTheRangeButNotTheSelection() {
        viewModel.nextRange()

        XCTAssertEqual(notes.selected, Day(2026, 10, 28))
        XCTAssertEqual(viewModel.range, Day(2026, 11, 2) ... Day(2026, 11, 8))
        XCTAssertEqual(observer.events, [.wanted(Day(2026, 11, 2), Day(2026, 11, 8))])

        viewModel.previousRange()
        viewModel.previousRange()

        XCTAssertEqual(viewModel.range, Day(2026, 10, 19) ... Day(2026, 10, 25))
    }

    func testSelectingADayInAnotherWeekMovesTheRangeFirst() {
        viewModel.select(Day(2026, 11, 4))

        XCTAssertEqual(viewModel.range, Day(2026, 11, 2) ... Day(2026, 11, 8))
        XCTAssertEqual(observer.events, [.wanted(Day(2026, 11, 2), Day(2026, 11, 8)), .selected(Day(2026, 11, 4))])
    }

    func testSelectingADayInTheRangeKeepsTheRange() {
        viewModel.show()
        observer.events = []

        viewModel.select(Day(2026, 10, 29))

        XCTAssertEqual(viewModel.range, Day(2026, 10, 26) ... Day(2026, 11, 1))
        XCTAssertEqual(observer.events, [.selected(Day(2026, 10, 29))])
    }

    func testFollowsASelectionMadeElsewhere() {
        notes.select(Day(2026, 11, 10))

        viewModel.followSelection()

        XCTAssertEqual(viewModel.range, Day(2026, 11, 9) ... Day(2026, 11, 15))
    }

    func testFollowingBringsBackAPagedAwayWeek() {
        viewModel.nextRange()

        viewModel.followSelection()

        XCTAssertEqual(viewModel.range, Day(2026, 10, 26) ... Day(2026, 11, 1))
    }

    func testFollowingInsideTheRangeChangesNothing() {
        viewModel.followSelection()

        XCTAssertEqual(observer.events, [])
    }
}
