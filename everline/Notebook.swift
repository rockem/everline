import Foundation

/// The composition root: a model, the persistor that keeps it in step with a store, and the lifetime of both (the
/// model only holds its observer weakly).
final class Notebook {
    let model: NoteRangeModel
    private let lifecycle: AppLifecycle
    private let persistor: NotePersistor
    private let clock: () -> Day
    /// The day Everline was left on, while it is away. Leaving sets it only when empty, so a later sleep cannot
    /// overwrite it; returning compares it with the clock and clears it.
    private var leftOn: Day?

    init(
        store: NoteStore,
        clock: @escaping () -> Day,
        calendar: DayCalendar,
        scheduler: Scheduler = MainQueueScheduler(),
        lifecycle: AppLifecycle = AppLifecycle(),
        timing: AutosaveTiming = .standard
    ) {
        self.clock = clock
        model = NoteRangeModel(today: clock(), calendar: calendar)
        self.lifecycle = lifecycle
        persistor = NotePersistor(
            store: store,
            model: model,
            scheduler: scheduler,
            lifecycle: lifecycle,
            timing: timing
        )
        model.observer = persistor
        lifecycle.whenLeaving { [weak self] in self?.left() }
        lifecycle.whenReturning { [weak self] in self?.returned() }
        lifecycle.whenDateChanged { [weak self] in self?.advanceToday() }
    }

    /// The app tells the notebook when a scene leaves `active` (iOS; macOS reports this itself).
    func leaving() {
        lifecycle.leaving()
    }

    /// The app tells the notebook when a scene becomes `active` (iOS; macOS reports this itself).
    func returning() {
        lifecycle.returning()
    }

    private func left() {
        leftOn = leftOn ?? clock()
    }

    private func returned() {
        advanceToday()
        if let leftOn, leftOn != clock() {
            model.selectToday()
        }
        leftOn = nil
    }

    private func advanceToday() {
        model.advanceToday(to: clock())
    }
}

extension Notebook {
    /// The real notebook: the SQLite file from `NotebookDatabase.defaultLocation()` (`EVERLINE_DIR` overrides the
    /// folder) behind the retry-then-crash policy. `EVERLINE_TODAY=YYYY-MM-DD` overrides today so UI tests are
    /// deterministic.
    static func makeDefault() -> Notebook {
        let store: NoteStore
        do {
            let location = try NotebookDatabase.defaultLocation()
            store = try RetryingNoteStore(SQLiteNoteStore(database: NotebookDatabase(path: location)))
        } catch {
            fatalError("Cannot open the notebook: \(error)")
        }
        let calendar = DayCalendar(.current)
        let fixed = todayFromEnv()
        return Notebook(store: store, clock: { fixed ?? calendar.day(of: Date()) }, calendar: calendar)
    }

    static func todayFromEnv() -> Day? {
        let todayEnv = ProcessInfo.processInfo.environment["EVERLINE_TODAY"]
        return todayEnv.flatMap { Day(iso: $0) }
    }
}
