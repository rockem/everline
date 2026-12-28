# US-9a: Markdown headings (#9)

Spec: [US-9 design](../specs/2026-12-25-us9-markdown-styling-design.md). First of two plans;
[US-9b](2026-12-25-us9b-markdown-emphasis.md) adds emphasis and code.

## Concept

A line that starts with one to six `#` and a space becomes bold, with the `#` marks dimmed. This plan builds the whole
path from edit to styled text with that single rule, so US-9b only adds rules and fonts.

## Parts

| Part                       | Role                                                                           |
| -------------------------- | ------------------------------------------------------------------------------ |
| `MarkdownScanner` (new)    | pure: one line of text in, styled spans out; knows no fonts, colors or views   |
| `NoteTypography`           | turns a style into attributes: base ones plus font and color                   |
| `MarkdownStyler` (new)     | restyles given lines of a text storage: reset to base, scan, apply; both OSes  |
| `NoteEditor`               | decides when to restyle                                                        |
| `Theme`, `everline/Fonts/` | platform-color version of `secondaryText` for markers; IBM Plex Mono SemiBold  |

## Data

- A **style** is a set of flags: `bold` and `marker` now, `italic` and `code` in US-9b.
- A **span** is a range in the line plus its style. Spans do not overlap; text without a span has the base look.
- Ranges are `NSRange` (UTF-16), the text storage's own indexing, so emoji do not shift them.

## Flow

- **Edit** (typing, paste, undo, redo): the text storage reports the edited range. It is widened to whole lines, plus
  the line after an inserted line break, because Return in the middle of a heading leaves a plain second half. Those
  lines are restyled within the same edit; the binding gets the plain string as now.
- **Whole text set, or Dynamic Type change:** `applyTypography` restyles every line.
- **IME:** no restyling while there is marked text. The end of a composition restyles its line explicitly, since the
  last storage edit may arrive while the text still counts as marked.
- **Typing attributes** stay the base ones, so a heading's bold does not leak into the next line.

iOS moves to the same storage-level hook, so both platforms share the styler and differ only in the wiring.

## Risks, settled first

The hook is the one uncertain piece. Restyling before the storage fixes its attributes keeps the fallback font for
emoji, but widening the edited range at that point can make the caret jump. Start there, with the caret, emoji and undo
tests written first. If the caret moves, restyle right after the edit instead.

## Tests

- **Unit:** the scanner's heading rule and its near misses (`#tag`, seven `#`, a leading space), with emoji.
- **Component** (`NoteEditorTests`): styled while typing, on load, and after undo and redo; back to plain when the `#`
  goes; Return inside a heading; caret, line height and marked text untouched; the binding stays plain.
- `FontsTests` gets the new font. iOS gets the compile check, and a look in the simulator for Dynamic Type.

## Docs

`docs/ARCHITECTURE.md` and `CLAUDE.md` (editor, typography and fonts), then the `architecture-page` agent.
