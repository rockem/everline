# Today moves on (#25)

## Concept

- While Everline is in use and the date changes, the Today label moves. The selected note and the shown week stay.
- When you come back and the date differs from the day you left, Everline selects the new today and shows its week.

## Data

- `NoteRangeModel.today` becomes `private(set) var`.
- `Notebook` keeps one optional day, `leftOn`. Leaving sets it if empty (a later sleep must not overwrite it);
  returning compares it with the clock and clears it.
- The current day comes from an injected clock (`() -> Day`). With `EVERLINE_TODAY` it is fixed.

## Model

Two separate operations, both passive as before:

- Advance today: changes the label only.
- Open today: selects today and moves the range to its week, also when today is already selected but the week was
  paged away. Unsaved text is written through the existing selection and range notifications.

## Lifecycle

`AppLifecycle` reports leaving, returning and a date change, to more than one listener (`NotePersistor` already takes
leaving).

| Event      | macOS                                                   | iOS                    |
| ---------- | ------------------------------------------------------- | ---------------------- |
| Leaving    | resign active, system or display sleep, quit, close     | scene leaves `active`  |
| Returning  | become active; wake, only if Everline is the active app | scene becomes `active` |
| Date moved | `NSCalendarDayChanged`, delivered on the main queue     | the same               |

## Flow

- Date moved: `Notebook` advances today.
- Returning: `Notebook` advances today, and opens it if `leftOn` is set and differs.

The order of the midnight notification and the wake does not matter, because `leftOn` still holds the old day.

## Tests

- Model: advancing keeps selection and range; opening today after paging away.
- `Notebook`, with a fake clock and a private notification center: midnight in use, return on a later day, return on
  the same day, midnight arriving before the wake, leave followed by sleep, wake while inactive.
- Component: the strip moves its Today label.
- By hand on macOS: sleep overnight (or change the system date) with Everline in front.

## Docs

Update `docs/ARCHITECTURE.md` and `CLAUDE.md` for the lifecycle events.
