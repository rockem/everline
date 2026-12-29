# US-9b: Markdown emphasis and code (#9)

Spec: [US-9 design](../specs/2026-12-25-us9-markdown-styling-design.md). Needs
[US-9a](2026-12-25-us9a-markdown-headings.md), and completes #9.

## Concept

`*italic*`, `**bold**`, `***both***` and `` `code` `` are styled inside a line, headings included. The path from edit to
styled text exists after US-9a, so the work is in the scanner; `NoteEditor` and `MarkdownStyler` should not change.

## Parts

| Part                       | Change                                                                          |
| -------------------------- | ------------------------------------------------------------------------------- |
| `MarkdownScanner`          | inline rules; styles gain `italic` and `code`                                   |
| `NoteTypography`           | font chosen from bold and italic together; code gets the accent color           |
| `Theme`, `everline/Fonts/` | platform-color version of `selectedText`; IBM Plex Mono Italic, SemiBold Italic |

## How a line is scanned

1. **Heading:** as in US-9a; it gives the whole line `bold`.
2. **Code spans:** a backtick pairs with the next one. What is between them is `code` and closed to step 3.
3. **Emphasis:** go through the runs of `*` from left to right, keeping a stack of open ones. A run can open when no
   space follows it, and close when no space precedes it. A closing run closes the innermost match first, so
   `**bold *both***` works.
4. **Merge:** styles add up where they overlap (heading + italic is SemiBold Italic) and are cut into the
   non-overlapping spans the styler expects. `marker` is given only to markers that found their pair.

Anything unpaired stays plain, which is also what makes text plain again when a marker is deleted.

## Behavior to expect

- `2 * 3 * 4` stays plain, but `2*3*4` makes the 3 italic, as in standard Markdown. Backticks are the way around it.
- Typing `**bold**` passes through `**bold*`, which has no valid pair for `**`. It must stay plain at that moment, not
  flash italic, so a run of two is never split to match a single `*`.
- Empty pairs (`**`, `****`, two backticks) are plain text.
- `**bold**` in a heading looks like the rest of the heading, apart from the dimmed markers.

## Tests

- **Unit:** most of the coverage: each rule, nesting, unpaired and empty markers, markers inside code, emphasis in a
  heading, emoji before a marker.
- **Component** (`NoteEditorTests`): one check per look (font and color), plus closing a pair, breaking it, and undo.
  Line height stays the same with every font.
- `FontsTests` gets the two new fonts. iOS gets the compile check.

## Docs

`CLAUDE.md` (scanner rules, fonts) and `docs/ARCHITECTURE.md` if the picture changed, then the `architecture-page`
agent.
