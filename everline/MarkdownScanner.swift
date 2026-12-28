import Foundation

/// How a piece of note text looks because of its markdown. Styles add up.
struct MarkdownStyle: OptionSet, Hashable {
    let rawValue: Int

    static let bold = MarkdownStyle(rawValue: 1 << 0)
    /// The syntax itself, such as the `#` of a heading.
    static let marker = MarkdownStyle(rawValue: 1 << 1)
}

/// A styled range of a line, in UTF-16 units like the text storage.
struct MarkdownSpan: Equatable {
    let range: NSRange
    let style: MarkdownStyle
}

/// Finds the markdown in one line of text. It knows nothing about fonts, colors or text views.
enum MarkdownScanner {
    /// The styled spans of `line`, in order and without overlaps. Text outside them has the base look.
    static func spans(in line: String) -> [MarkdownSpan] {
        let marks = line.prefix { $0 == "#" }.count
        guard isHeader(line, marks: marks) else { return [] }
        let length = line.utf16.count
        return [
            MarkdownSpan(range: NSRange(location: 0, length: marks), style: [.bold, .marker]),
            MarkdownSpan(range: NSRange(location: marks, length: length - marks), style: .bold)
        ]
    }

    /// One to six `#` at the start of the line, then a space.
    private static func isHeader(_ line: String, marks: Int) -> Bool {
        (1 ... 6).contains(marks) && line.dropFirst(marks).first == " "
    }
}
