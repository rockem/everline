import Foundation

/// The composition root: the persistor that keeps a model in step with a store, and the lifetime of both (the model
/// only holds its observer weakly). The model is made by the caller, which also hands it to the views.
final class Notebook {
    private let model: NoteRangeModel
    private let lifecycle: AppLifecycle
    private let persistor: NotePersistor
    private let clock: () -> Day
    /// The day Everline was left on, while it is away. Leaving sets it only when empty, so a later sleep cannot
    /// overwrite it; returning compares it with the clock and clears it.
    private var leftOn: Day?

    init(
        model: NoteRangeModel,
        store: NoteStore,
        clock: @escaping () -> Day,
        scheduler: Scheduler = MainQueueScheduler(),
        lifecycle: AppLifecycle = AppLifecycle(),
        timing: AutosaveTiming = .standard
    ) {
        self.model = model
        self.clock = clock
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
        let day = clock()
        model.advanceToday(to: day)
        if let leftOn, leftOn != day {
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
    /// folder) behind the retry-then-crash policy, over the given model.
    static func makeDefault(model: NoteRangeModel, clock: @escaping () -> Day) -> Notebook {
        let store: NoteStore
        do {
            let location = try NotebookDatabase.defaultLocation()
            store = try RetryingNoteStore(SQLiteNoteStore(database: NotebookDatabase(path: location)))
        } catch {
            fatalError("Cannot open the notebook: \(error)")
        }
        return Notebook(model: model, store: store, clock: clock)
    }
}
