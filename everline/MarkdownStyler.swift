#if os(macOS)
    import AppKit
#else
    import UIKit
#endif

/// Gives the lines of a text storage their look: the note typography, plus what the markdown in each line asks for.
/// It only touches attributes, never the text.
enum MarkdownStyler {
    /// Restyles every line that `range` touches, and the line after a break at its end.
    static func style(_ storage: NSTextStorage, linesIn range: NSRange) {
        let lines = wholeLines(touchedBy: range, in: storage.string as NSString)
        storage.setAttributes(NoteTypography.attributes(), range: lines)
        applyMarkdown(to: storage, in: lines)
        // Brings back the fallback fonts for characters the note font lacks, such as emoji.
        storage.fixAttributes(in: lines)
    }

    /// Looks one character past `range`: a break typed inside a heading leaves its second half on the next line.
    private static func wholeLines(touchedBy range: NSRange, in text: NSString) -> NSRange {
        let end = min(NSMaxRange(range) + 1, text.length)
        return text.lineRange(for: NSRange(location: range.location, length: end - range.location))
    }

    private static func applyMarkdown(to storage: NSTextStorage, in lines: NSRange) {
        let text = storage.string as NSString
        text.enumerateSubstrings(in: lines, options: .byLines) { line, lineRange, _, _ in
            for span in MarkdownScanner.spans(in: line ?? "") {
                storage.addAttributes(NoteTypography.attributes(for: span.style),
                                      range: span.range.shifted(by: lineRange.location))
            }
        }
    }
}

private extension NSRange {
    func shifted(by offset: Int) -> NSRange {
        NSRange(location: location + offset, length: length)
    }
}
