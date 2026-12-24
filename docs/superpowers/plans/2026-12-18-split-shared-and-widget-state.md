# Split shared state from widget state

## Concept

`NoteRangeModel` holds two kinds of state. Today, the selected day, the note text and the loaded notes are used by the
whole page (strip, title, editor, persistor, rollover). The range and its paging are used only by `WeekStrip`. Because
they live in one object, `MyApp` and `Notebook` both have to know it, and every new component would add to that.

Split it:

- **`NotesModel`** (name open): app-wide, passive, `@Observable`. Today, selected day, text, the notes it holds, the
  calendar. Tells its observer about edits and selection changes. The one object the page shares.
- **`WeekStripViewModel`**: widget state, owned by `WeekStrip` (`@State`). The range, paging, and the seven days to
  show. Reads the shared model from the SwiftUI environment.

A new widget (a month view, search) brings its own small state object and touches nothing else.

## Data

| Object               | Holds                                                 | Lives in                            |
| -------------------- | ----------------------------------------------------- | ----------------------------------- |
| `NotesModel`         | `today`, `selected`, `text`, notes by day, `calendar` | made in `MyApp`, in the environment |
| `WeekStripViewModel` | `range`, `weekDays`, `nextRange()`, `previousRange()` | `@State` of `WeekStrip`             |

`MyApp` stops being the place every model is wired: it builds the shared model, the notebook and the environment.
`Notebook` keeps its role (persistor, lifecycle, rollover) and stays the only holder of the shared model besides the
views.

## Flow

- **Select a day:** the strip calls `notes.select(day)`. The model announces it; the persistor saves the previous day.
  `WeekStripViewModel` sees `selected` leave its range and moves to that day's week.
- **Page the strip:** `WeekStripViewModel` moves itself and tells the model which days it needs (`show(range)`). The
  model announces it; the persistor saves pending text, then loads those days with `loadNotes`.
- **Today moves on / return on a later day:** `Notebook` calls `advanceToday` and `selectToday` on the shared model as
  now. The strip must show the week again even when today was already selected, so `selectToday()` also bumps a request
  counter the strip observes. (The alternative, a second observer on the model, adds a registration for one signal.)
- **Several widgets:** the model keeps one wanted range for now. If a second widget needs different days, it becomes
  the union of what widgets ask for. Not built until needed.

## Observer

`NoteRangeObserver` keeps `textEdited` and `selectionChanged`. `rangeChanged` becomes `wantedRangeChanged`, sent when a
widget calls `show(range)`. `NotePersistor` is unchanged otherwise; attaching it still reports the current wanted range.

## Steps (each ends green)

1. Extract `WeekStripViewModel` and its tests from the model; the model delegates to it, nothing else changes.
2. Move ownership: `WeekStrip` owns `WeekStripViewModel`, reads the shared model from the environment; `ContentView`
   stops passing the model down by hand. Rename the model.
3. Replace `rangeChanged` with the widget-driven `show(range)` and update the persistor, `Notebook` and their tests.
4. Docs, architecture page.

## Tests

- Shared model: keeps its current tests for text, selection, loading, observer, today (range tests move out).
- `WeekStripViewModel`: week logic, paging keeps the selection, following a selection outside the range.
- Persistor and `Notebook`: same behavior, new event name; `Notebook` tests keep their own reference to the model.
- Component: `WeekStrip` through ViewInspector with its own `WeekStripViewModel`; `ContentView` with an injected model.
- E2E flows stay unchanged and are the safety net for the refactor.

## Docs

Update `docs/ARCHITECTURE.md` and `CLAUDE.md` (the model paragraph), then run the `architecture-page` agent. Open an
issue for it, since this is a refactor with no visible change.

## Open

- The shared model's name: `NotesModel`, or something closer to the page (`NotebookModel` clashes with `Notebook`).
- Whether the "show the week again" signal is a counter or a second observer.
