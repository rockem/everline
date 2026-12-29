# US-9: Markdown Headings and Emphasis — Design

Issue: [#9](https://github.com/rockem/everline/issues/9). Builds on the note editor and `NoteTypography`.

## Intent

Structure a note from the keyboard: type plain Markdown and see it styled right away. The text stays exactly what was
typed; only its look changes.

```text
## Standup               <- "##" dimmed, whole line bold
Talked to **Dana** about *timing* of `sync`
          ^^    ^^       ^      ^    ^    ^  dimmed, still editable
```

## Goals

- `#` to `######` headings, `**bold**`, `*italic*` and `` `code` `` are styled as you type, on load and after undo.
- The same rules and look on macOS and iOS.
- Stored text stays plain Markdown. No change to the model, the persistor or the database.

## Non-goals

- Hiding markers. They are always visible, dimmed. (Decided; hiding may come later.)
- Larger headings. A heading is just bold, the same for all six levels. (Decided.)
- `_italic_`, `__bold__`, backslash escapes, fenced code blocks, links, and emphasis across lines.
- Lists and checkboxes (#10, #11), formatting shortcuts such as Cmd-B.

## Anti-goals

- Styling that changes the text, adds undo steps, moves the caret or disturbs IME composition.
- Typing that slows down as a note grows.

## Approaches

- **A. Our own line scanner (picked).** Small, fast, testable, no dependency, and lists and checkboxes can extend it.
  It covers a subset of Markdown, and odd nesting may look different from other apps.
- **B. Apple's `swift-markdown`.** Full Markdown rules, but a second third-party package, a reparse of the whole note
  on each edit, and marker positions still to be worked out by us.

Revisit when tables or full nesting are wanted. Notes are plain Markdown, so switching needs no migration.

## Parts

- **Scanner** (new): a pure function from the text of one line to styled ranges (bold, italic, code, marker). It knows
  nothing about fonts, colors or text views, so a parser could replace it without touching the editor.
- **`NoteTypography`**: turns those styles into attributes on top of the base ones. Line height, letter spacing and
  baseline stay the same for every style.
- **`NoteEditor`**: decides when to restyle. Both platforms apply the result to their text storage.
- **Fonts**: IBM Plex Mono SemiBold, Italic and SemiBold Italic join Regular in `everline/Fonts/`. On iOS they follow
  Dynamic Type like the regular font.

## Flow

1. An edit (typing, paste, undo, redo) changes the text storage.
2. The lines the edit touched are reset to the base attributes, scanned and styled. Other lines are left alone.
3. The plain string goes to the binding as it does today.

Setting the whole text (loading a note, a change from outside) or a Dynamic Type change restyles every line. While the
IME has marked text nothing is restyled; the line is styled once the composition ends.

## Rules

- **Heading:** one to six `#` at the start of the line, then a space. The whole line is bold. `#tag` and seven `#` are
  plain text.
- **Emphasis:** needs a closing marker on the same line and no space just inside the markers, so `2 * 3 * 4` stays
  plain. `***both***` is bold italic, and italic may sit inside bold.
- **Code:** a `*` inside a code span is not a marker. Emphasis around a code span does apply to it, as in standard
  Markdown.
- **Unfinished syntax** looks like plain text until its closing marker is typed.
- **In a heading,** emphasis and code still apply, on top of bold.

## Look (my calls)

- Bold is SemiBold (600), as `NoteTypography` already anticipates.
- Markers have their own color, deliberately faint in both modes, in light mode even fainter than the
  placeholder.
- Code uses the accent color (`selectedText` values) with no background, since note text is already monospaced.
- `Theme` gets platform-color versions of both, because the native text views need them.

## Testing

- **Unit:** the scanner, covering each rule above and text with emoji (ranges must match the text storage's indexing).
- **Component** (`NoteEditorTests`, macOS): styling while typing, on load, and after undo and redo; removing a marker
  removes the style; the binding gets the plain text; the caret stays put; marked text is left alone; styled lines
  keep their height.
- No new e2e test. iOS gets the compile check, as there are no iOS tests.

`docs/ARCHITECTURE.md` and `CLAUDE.md` are updated with the new part and the fonts.

## Left to the builder

Names and file layout, how the scanner is written, and which text storage callback triggers the restyle.
