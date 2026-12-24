import Foundation
import Observation

/// Hears about changes as they happen, with the data in the call, so it never has to read the model mid-change.
protocol NotesObserver: AnyObject {
    func textEdited(day: Day, text: String)
    func selectionChanged(to day: Day)
    /// The days the model wants notes for changed; `first...last` is the new range.
    func wantedRangeChanged(from first: Day, to last: Day)
}

/// The state the whole page shares: today, the selected day, and the notes of the days it holds. Widgets say which days
/// they need with `show(_:)`; the model holds those plus the selected day. Passive: it announces changes to its
/// observer and never loads, saves or schedules anything itself.
@Observable
final class NotesModel {
    private(set) var today: Day
    private(set) var selected: Day
    /// The days the model holds notes for besides the selected one, as the widgets asked with `show(_:)`. It starts as
    /// the selected day alone, and selecting a day outside it wants that day.
    private(set) var wanted: ClosedRange<Day>
    /// Counts the times a widget was asked to bring the selected day into view, also when it was already selected.
    private(set) var revealRequests = 0
    let calendar: DayCalendar
    private var notes: [Day: String] = [:]
    /// Attaching an observer reports the wanted range to it, so it can load what the model starts on.
    @ObservationIgnored weak var observer: NotesObserver? {
        didSet { observer?.wantedRangeChanged(from: wanted.lowerBound, to: wanted.upperBound) }
    }

    init(today: Day, calendar: DayCalendar) {
        self.today = today
        selected = today
        wanted = today ... today
        self.calendar = calendar
    }

    var text: String {
        get { notes[selected] ?? "" }
        set {
            guard newValue != text else { return }
            notes[selected] = newValue.isEmpty ? nil : newValue
            observer?.textEdited(day: selected, text: newValue)
        }
    }

    /// Whether the day's note has any text. Only days the model holds (the wanted range and the selected day) can have
    /// one.
    func hasNote(on day: Day) -> Bool {
        !(notes[day] ?? "").isEmpty
    }

    /// A widget needs the notes of these days (it replaces what the widgets asked for before).
    func show(_ range: ClosedRange<Day>) {
        guard range != wanted else { return }
        wanted = range
        observer?.wantedRangeChanged(from: range.lowerBound, to: range.upperBound)
    }

    /// Replaces the notes of the wanted range, keeping the selected day's own text when it lies outside the range.
    /// Changes no selection and tells no one.
    func loadNotes(_ loaded: [Day: String]) {
        let selectedText = wanted.contains(selected) ? nil : notes[selected]
        notes = loaded
        notes[selected] = selectedText ?? notes[selected]
    }

    /// Selects a day. A day outside the wanted range becomes the wanted range, so its note is always held.
    func select(_ day: Day) {
        guard day != selected else { return }
        selected = day
        observer?.selectionChanged(to: day)
        show(wanted.contains(day) ? wanted : day ... day)
    }

    /// The date moved on: only the Today label follows. The selection stays.
    func advanceToday(to day: Day) {
        today = day
    }

    /// Selects today and asks the widgets to bring it into view, also when it is already selected.
    func selectToday() {
        select(today)
        revealRequests += 1
    }
}
