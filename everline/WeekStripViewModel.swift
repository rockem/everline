import Foundation
import Observation

/// The state only the week strip needs: which week it shows. It pages and follows the selection, and tells the model
/// which days it needs. The selection itself lives in `NotesModel`.
@Observable
final class WeekStripViewModel {
    private let notes: NotesModel
    private(set) var range: ClosedRange<Day>

    init(notes: NotesModel) {
        self.notes = notes
        range = Self.week(of: notes.selected, in: notes.calendar)
    }

    private static func week(of day: Day, in calendar: DayCalendar) -> ClosedRange<Day> {
        let days = calendar.week(of: day)
        return (days.first ?? day) ... (days.last ?? day)
    }

    var weekDays: [Day] {
        notes.calendar.week(of: range.lowerBound)
    }

    /// The strip appeared: the model needs the notes of its days.
    func show() {
        notes.show(range)
    }

    func nextRange() {
        shiftRange(by: 7)
    }

    func previousRange() {
        shiftRange(by: -7)
    }

    private func shiftRange(by days: Int) {
        let first = notes.calendar.adding(days: days, to: range.lowerBound)
        let last = notes.calendar.adding(days: days, to: range.upperBound)
        move(to: first ... last)
    }

    /// Selects a day, moving to its week first when it lies outside the shown one.
    func select(_ day: Day) {
        if !range.contains(day) {
            move(to: Self.week(of: day, in: notes.calendar))
        }
        notes.select(day)
    }

    /// Something else changed the selection or asked to reveal it: show the selected day's week if it is not shown.
    func followSelection() {
        if !range.contains(notes.selected) {
            move(to: Self.week(of: notes.selected, in: notes.calendar))
        }
    }

    private func move(to newRange: ClosedRange<Day>) {
        range = newRange
        notes.show(newRange)
    }
}
