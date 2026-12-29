import AppKit
@testable import everline
import XCTest

/// How `NoteEditor` styles markdown as the text changes.
@MainActor
final class MarkdownStylingTests: NoteEditorTestCase {
    func testLoadedHeadingIsBoldWithDimmedMarks() {
        box.text = "intro\n# Plan\nplain"
        let textView = host()

        assertLook(of: textView, at: 0, [], Theme.noteText)
        assertLook(of: textView, at: 6, .bold, Theme.noteMarker)
        assertLook(of: textView, at: 8, .bold, Theme.noteText)
        assertLook(of: textView, at: 13, [], Theme.noteText)
    }

    /// Checks for bold and italic, not for a font name, so the note font can change.
    private func assertLook(of textView: NSTextView, at index: Int, _ traits: NSFontDescriptor.SymbolicTraits,
                            _ color: NSColor, file: StaticString = #filePath, line: UInt = #line) {
        let attributes = textView.textStorage?.attributes(at: index, effectiveRange: nil) ?? [:]
        let found = (attributes[.font] as? NSFont)?.fontDescriptor.symbolicTraits
        XCTAssertEqual(found?.intersection([.bold, .italic]), traits, file: file, line: line)
        XCTAssertEqual(attributes[.foregroundColor] as? NSColor, color, file: file, line: line)
    }

    func testHeadingIsStyledWhileTyping() {
        let textView = host()

        type("# Plan", into: textView)

        assertLook(of: textView, at: 2, .bold, Theme.noteText)
        XCTAssertEqual(box.text, "# Plan")
    }

    func testReturnInHeadingLeavesPlainRest() {
        box.text = "# Plan today"
        let textView = host()
        textView.setSelectedRange(NSRange(location: 6, length: 0))

        type("\n", into: textView)

        assertLook(of: textView, at: 2, .bold, Theme.noteText)
        assertLook(of: textView, at: 8, [], Theme.noteText)
    }

    func testCaretStaysWhereTheEditLeftIt() {
        box.text = "# Plan\nnext"
        let textView = host()
        textView.setSelectedRange(NSRange(location: 3, length: 0))

        type("x", into: textView)

        XCTAssertEqual(textView.selectedRange(), NSRange(location: 4, length: 0))
    }

    func testEmojiInHeadingKeepsAFontThatHasIt() {
        let textView = host()

        type("# 🎉 Plan", into: textView)

        let font = textView.textStorage?.attribute(.font, at: 2, effectiveRange: nil) as? NSFont
        XCTAssertEqual(font?.fontName, "AppleColorEmoji")
    }

    func testCompositionIsStyledOnlyWhenCommitted() {
        let textView = compose("# に")
        assertLook(of: textView, at: 0, [], Theme.noteText)

        type("# 日", into: textView)

        XCTAssertEqual(box.text, "# 日")
        assertLook(of: textView, at: 0, .bold, Theme.noteMarker)
    }

    /// An editor with `text` still being composed by an input method.
    private func compose(_ text: String) -> NSTextView {
        let textView = host()
        textView.setMarkedText(text, selectedRange: NSRange(location: (text as NSString).length, length: 0),
                               replacementRange: NSRange(location: NSNotFound, length: 0))
        XCTAssertTrue(textView.hasMarkedText())
        return textView
    }

    func testCodeHasTheAccentColor() {
        box.text = "`ls`"
        let textView = host()

        assertLook(of: textView, at: 0, [], Theme.noteMarker)
        assertLook(of: textView, at: 1, [], Theme.noteCode)
    }

    func testItalicFont() {
        box.text = "*very*"
        let textView = host()

        assertLook(of: textView, at: 1, .italic, Theme.noteText)
    }

    func testBoldItalicFont() {
        box.text = "***now***"
        let textView = host()

        assertLook(of: textView, at: 3, [.bold, .italic], Theme.noteText)
    }
}
