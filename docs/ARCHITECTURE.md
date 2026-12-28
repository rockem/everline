# Architecture

How Everline is put together, and why. Only the significant structure is here: who owns what, who talks to whom, and the
flows that cross those boundaries. Product intent is in `PRD.md` and `MVP.md`; the day-to-day commands and conventions
are in `CLAUDE.md`.

## Principles

- **A passive model.** `NotesModel` holds state and announces changes. It never loads, saves, retries or schedules.
- **Policy lives in one place.** `NotePersistor` decides when to load and save. `RetryingNoteStore` decides what a
  failure means. Neither the model nor the views know about either.
- **Everything storage-specific is behind `NoteStore`.** SQLite and GRDB appear only in `everline/SQLite/`.
- **Wiring is explicit.** `MyApp` makes the calendar, the clock and the model; `Notebook` connects the persistor and
  the store to that model. There is no global state.
- **No visual terms below the views.** The shared model talks about a selected day and the days it is asked to hold, not
  strips, weeks on screen or highlights.

## Components

```mermaid
flowchart TD
    App[MyApp] -->|owns| NB[Notebook<br/>composition root]
    App -->|creates| M[NotesModel<br/>passive state]
    App -->|shows| CV[ContentView]
    CV --> WS[WeekStrip]
    CV --> NE[NoteEditor]

    NB -->|takes, keeps alive| M
    NB -->|creates and keeps alive| P[NotePersistor<br/>load and save policy]
    NB -->|builds store stack| R[RetryingNoteStore<br/>failure policy]

    CV -->|reads and writes| M
    WS -->|owns| VM[WeekStripViewModel<br/>the shown week]
    VM -->|show, select| M
    WS -->|reads| M
    M -.->|events, weak| P
    P -->|loadNotes| M
    P -->|notes, save| R
    R -->|decorates| S[SQLiteNoteStore]
    S --> DB[NotebookDatabase<br/>file and migrations]
```

| Part                  | Responsibility                                                                                  |
| --------------------- | ----------------------------------------------------------------------------------------------- |
| `Notebook`            | Takes the model, builds the persistor, attaches the observer, keeps both alive.                 |
| `NotesModel`          | Today, the selected day, the notes of the days widgets asked for plus the selected day.         |
| `WeekStripViewModel`  | The week the strip shows: paging, following the selection; tells the model which days it needs. |
| `NotePersistor`       | Keeps unsaved edits; writes them on a move, pause or exit, retries failures; loads ranges.      |
| `RetryingNoteStore`   | Retries a failed store call, then runs the give-up handler (the app crashes on purpose).        |
| `NoteStore`           | The protocol notes live behind: `notes(scope:from:to:)` and `save(_:for:)`.                     |
| `SQLiteNoteStore`     | Plain SQL over GRDB. One note per scope and period; saving empty text deletes the row.          |
| `NotebookDatabase`    | Opens the file (`EVERLINE_DIR` can move it) and runs the numbered SQL migrations.               |
| `ContentView` and co. | SwiftUI shell: `WeekStrip`, `PageHeader`, and `NoteEditor` (a native text view, one binding).   |

## The model and its observer

The model and the persistor are the heart of the design. They reference each other, but in different ways: the model
holds its observer weakly and only announces; the persistor holds the model weakly and answers by calling
`loadNotes`.

```mermaid
classDiagram
    class NotesObserver {
        <<protocol>>
        textEdited(day, text)
        selectionChanged(to day)
        wantedRangeChanged(from first, to last)
    }
    class NotesModel {
        selected: Day
        wanted: ClosedRange~Day~
        text: String
        select(day)
        show(range)
        loadNotes(notes)
    }
    class WeekStripViewModel {
        range: ClosedRange~Day~
        nextRange()
        previousRange()
        select(day)
    }
    class NotePersistor {
        unsaved: day to text
    }
    NotesModel --> NotesObserver : weak observer
    NotePersistor ..|> NotesObserver
    WeekStripViewModel --> NotesModel : show, select
    NotePersistor --> NotesModel : weak, calls loadNotes
```

- Events are synchronous and carry their data, so the receiver never reads the model while it is mid-change. By the
  time `show(range)` returns, the new range is already loaded.
- **Shared state and widget state are separate.** The model holds what the whole page shares (today, selection, notes).
  Each widget keeps its own state: the strip's view model holds the shown week, pages it without touching the
  selection, and follows a selection made elsewhere. A widget tells the model which days it needs with `show(_:)`.
- Selecting a day outside the wanted range makes that day the wanted range, so the selected day's note is always held.
- Attaching an observer reports the wanted range (at first the selected day), so the first load needs no separate call.
- The persistor calls `loadNotes` from inside the model's own `wantedRangeChanged`. That reentrancy is deliberate; the
  model keeps the selected day's own text when it lies outside the loaded range.
- The weak references mean something must own both objects. That is `Notebook`.

## Flows

### Launch

```mermaid
sequenceDiagram
    participant App as MyApp
    participant NB as Notebook
    participant M as NotesModel
    participant P as NotePersistor
    participant R as RetryingNoteStore

    App->>M: create (today, calendar; selected today, week range)
    App->>NB: makeDefault(model, clock)
    NB->>P: create (store, model)
    NB->>M: observer = persistor
    M->>P: wantedRangeChanged(today, today)
    P->>R: notes(.day, today, today)
    R-->>P: notes
    P->>M: loadNotes(notes)
```

When the strip appears it calls `show(week)`, which loads the rest of the week the same way (see Paging).

### Typing and switching day

Typing only updates the model and the persistor's unsaved edits. Nothing is written until the selection or the wanted
range moves, typing pauses, or the app leaves, so an untouched day never gets a row.

```mermaid
sequenceDiagram
    participant V as View
    participant M as NotesModel
    participant P as NotePersistor
    participant R as RetryingNoteStore

    V->>M: text = "..."
    M->>P: textEdited(day, text)
    Note over P: unsaved[day] = text
    V->>M: select(otherDay)
    M->>P: selectionChanged(otherDay)
    P->>R: save(text, day)
    Note over P: unsaved[day] removed once saved
```

### Paging the week

```mermaid
sequenceDiagram
    participant V as WeekStripViewModel
    participant M as NotesModel
    participant P as NotePersistor
    participant R as RetryingNoteStore

    V->>V: nextRange()
    V->>M: show(range)
    M->>P: wantedRangeChanged(first, last)
    P->>R: save unsaved edits, if any
    P->>R: notes(.day, first, last)
    R-->>P: notes
    P->>M: loadNotes(notes)
    Note over M: selection unchanged
```

The save comes first because the selected day may lie inside the new range, and the store must hold its latest text
before it is read back.

### Autosave and leaving the app

The persistor arms an `AutosaveTimer` on every edit. An idle timer (2 seconds) restarts on each edit; a deadline timer
(5 seconds) starts at the first edit after a save and is not restarted. Whichever fires first flushes the unsaved edits
and cancels the other, so a pause saves quickly and continuous typing still saves every 5 seconds. Time comes from an
injected `Scheduler`, so tests move a manual clock instead of waiting.

```mermaid
sequenceDiagram
    participant M as NotesModel
    participant P as NotePersistor
    participant T as AutosaveTimer
    participant R as RetryingNoteStore
    participant X as Quit, close or background

    M->>P: textEdited(day, text)
    P->>T: edited()
    Note over T: idle restarts, deadline starts once
    T->>P: fire (pause or deadline)
    P->>R: save(text, day)
    X->>P: flush() via Notebook
    P->>R: save unsaved edits, if any
```

Leaving the app flushes synchronously. `AppLifecycle` reports leaving to every listener: on macOS the terminate,
window-close, resign-active and system or display sleep notifications; on iOS `MyApp` calls `leaving()` when the scene
leaves `active`. The views know nothing about it.

### Today moves on

`AppLifecycle` also reports returning (macOS: become active, or wake while Everline is the active app; iOS: scene
becomes `active`) and a date change (`NSCalendarDayChanged`). `Notebook` reads the day from an injected clock.

- Date change: the model's Today label advances (`advanceToday`); the selection stays.
- Leaving: `Notebook` remembers the day (`leftOn`) unless it already holds one, so a sleep after leaving cannot
  overwrite it.
- Returning: the label advances, and if `leftOn` differs from the clock the model selects today and asks the strip to
  show its week (`selectToday` bumps `revealRequests`, also when today was selected but the week was paged away).
  Unsaved text is written by the persistor through the resulting selection and wanted-range notifications. `leftOn` is
  cleared.

The order of the midnight notification and the wake does not matter, because `leftOn` still holds the old day.

### Failure

`RetryingNoteStore` wraps any `NoteStore`, so neither the model nor the persistor ever sees an error. A failed call is
retried a few times with a short pause. When the last attempt fails, the give-up handler runs; the app's handler is
`fatalError`, so a notebook that cannot be read or written crashes loudly instead of losing text silently.

## Persistence

- `notes` rows have a UUID `id`, a nullable `scope` (day, week, month, year, or none) and inclusive
  `start_date`/`end_date`. Today only day notes are used.
- The database is a file in Application Support. `EVERLINE_DIR` moves it, which tests rely on: the hosted unit tests
  set it through the shared scheme, and each UI test uses a fresh relative folder name.
- A migration is one SQL file in `everline/SQLite/Migrations/` named `NNNN-description.sql`. Shipped files are never
  edited; the next number is added.

## Look and feel

Views only read the model; the look lives in a few small types. `Theme` is the light/dark palette, `Fonts` registers the
bundled Manrope (interface) and IBM Plex Mono (notes), and `NoteTypography` holds the note text numbers that both native
text views apply. The screen is a week strip above one centered column holding `PageHeader` (the day as a large title)
and the editor, which draws its own empty-page placeholder so it lines up with the real text. Interface text scales with
Dynamic Type, and controls keep a 44 pt minimum hit area.

Markdown is styled in place: the note stays plain text and only its attributes change. After every edit, undo included,
the text storage reports the edited range and `MarkdownStyler` restyles just those lines: it resets them to the base
typography, asks `MarkdownScanner` (a pure function from a line to styled ranges) what is in them, and applies the
attributes `NoteTypography` has for each style. Text an input method is still composing is left alone until it is
committed.

## Day and calendar

`Day` is a time-zone-independent year, month and day, pure data. `DayCalendar` wraps a `Calendar` and does all day
arithmetic and week computation, so nothing uses 86 400-second offsets. The model takes a `DayCalendar` by injection,
which is how week logic is tested with fixed calendars.

## Where it is going

- **Wider ranges (months, years)** are meant to need no protocol change: `wantedRangeChanged` names only a range, and
  the `scope` column already allows other periods.
