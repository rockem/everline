@testable import everline
import SwiftUI
import ViewInspector
import XCTest

@MainActor
final class WeekStripTests: XCTestCase {
    private var model: NotesModel!
    private var viewModel: WeekStripViewModel!

    override func setUp() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        calendar.timeZone = TimeZone(identifier: "UTC")!
        model = NotesModel(today: Day(2026, 10, 28), calendar: DayCalendar(calendar))
        viewModel = WeekStripViewModel(notes: model)
    }

    func testShowsSevenDaysStartingOnMonday() throws {
        XCTAssertEqual(try dayIds(),
                       ["day-2026-10-26", "day-2026-10-27", "day-2026-10-28", "day-2026-10-29",
                        "day-2026-10-30", "day-2026-10-31", "day-2026-11-01"])
    }

    private func dayIds() throws -> [String] {
        try WeekStrip(notes: model, viewModel: viewModel).inspect().findAll(ViewType.Button.self)
            .map { try $0.accessibilityIdentifier() }
            .filter { $0.hasPrefix("day-") }
    }

    func testSelectedDayIsMarkedSelected() throws {
        XCTAssertEqual(try selectedIds(), ["day-2026-10-28"])
    }

    private func selectedIds() throws -> [String] {
        try dayIds().filter { id in
            try button(id).accessibilityTraits().contains(.isSelected)
        }
    }

    private func button(_ identifier: String) throws -> InspectableView<ViewType.Button> {
        try WeekStrip(notes: model, viewModel: viewModel).inspect()
            .find(viewWithAccessibilityIdentifier: identifier).button()
    }

    func testTodayLabelFollowsTheDate() throws {
        XCTAssertTrue(try button("day-2026-10-28").accessibilityLabel().string().contains("today"))
        XCTAssertFalse(try button("day-2026-10-29").accessibilityLabel().string().contains("today"))

        model.advanceToday(to: Day(2026, 10, 29))

        XCTAssertFalse(try button("day-2026-10-28").accessibilityLabel().string().contains("today"))
        XCTAssertTrue(try button("day-2026-10-29").accessibilityLabel().string().contains("today"))
    }

    func testDotMarksOnlyDaysWithNotes() throws {
        model.loadNotes([Day(2026, 10, 27): "yesterday", Day(2026, 10, 29): "tomorrow"])

        let withDot = try dayIds().filter { try hasNoteDot($0) }

        XCTAssertEqual(withDot, ["day-2026-10-27", "day-2026-10-29"])
    }

    private func hasNoteDot(_ identifier: String) throws -> Bool {
        (try? button(identifier).find(viewWithAccessibilityIdentifier: "note-dot")) != nil
    }

    func testDotAppearsWhenTheSelectedDayGetsText() throws {
        model.text = "hello"

        XCTAssertTrue(try hasNoteDot("day-2026-10-28"))
    }

    func testDayWithANoteSaysSoToVoiceOver() throws {
        model.loadNotes([Day(2026, 10, 29): "tomorrow"])

        XCTAssertTrue(try button("day-2026-10-29").accessibilityLabel().string().contains("has a note"))
        XCTAssertFalse(try button("day-2026-10-30").accessibilityLabel().string().contains("has a note"))
    }

    func testPressingADaySelectsIt() throws {
        try button("day-2026-10-29").tap()

        XCTAssertEqual(model.selected.id, "2026-10-29")
    }

    func testNextAndPreviousButtonsMoveByWeekAndKeepTheSelection() throws {
        try button("next-week").tap()

        XCTAssertEqual(model.selected.id, "2026-10-28")
        XCTAssertEqual(try dayIds().first, "day-2026-11-02")
        XCTAssertEqual(try dayIds().last, "day-2026-11-08")
        XCTAssertEqual(try selectedIds(), [])

        try button("previous-week").tap()

        XCTAssertEqual(try selectedIds(), ["day-2026-10-28"])
    }
}
