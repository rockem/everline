import Foundation

/// How a piece of note text looks because of its markdown. Styles add up.
struct MarkdownStyle: OptionSet, Hashable {
    let rawValue: Int

    static let bold = MarkdownStyle(rawValue: 1 << 0)
    /// The syntax itself, such as the `#` of a heading.
    static let marker = MarkdownStyle(rawValue: 1 << 1)
    static let code = MarkdownStyle(rawValue: 1 << 2)
    static let italic = MarkdownStyle(rawValue: 1 << 3)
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
        var styles = LineStyles(line)
        styleHeading(in: line, &styles)
        let codes = line.matches(of: #/`[^`]+`/#).map(\.range)
        for code in codes {
            styles.add(.code, to: code, markerLength: 1)
        }
        styleEmphasis(in: line, outside: codes, &styles)
        return styles.spans
    }

    /// One to six `#` at the start of the line, then a space.
    private static func styleHeading(in line: String, _ styles: inout LineStyles) {
        guard let heading = line.prefixMatch(of: #/(#{1,6}) /#) else { return }
        styles.add(.bold, to: line.startIndex ..< line.endIndex)
        styles.add(.marker, to: heading.1.startIndex ..< heading.1.endIndex)
    }

    /// Goes through the runs of `*` from left to right. Each one closes the open runs it pairs with, innermost first;
    /// what is left of it may open.
    private static func styleEmphasis(in line: String, outside codes: [Range<String.Index>],
                                      _ styles: inout LineStyles) {
        var open: [Substring] = []
        for run in starRuns(in: line, outside: codes) {
            var rest = run
            while canClose(run, in: line), let index = open.lastIndex(where: { isPair($0, rest) }) {
                let opener = open[index]
                let length = min(opener.count, rest.count)
                let range = opener.suffix(length).startIndex ..< rest.prefix(length).endIndex
                styles.add(emphasis[length], to: range, markerLength: length)
                open.replaceSubrange(index..., with: [opener.dropLast(length)])
                rest = rest.dropFirst(length)
            }
            if canOpen(run, in: line) {
                open.append(rest)
            }
        }
    }

    private static func starRuns(in line: String, outside codes: [Range<String.Index>]) -> [Substring] {
        line.matches(of: #/\*+/#).map(\.output).filter { run in
            run.count < emphasis.count && !codes.contains { $0.contains(run.startIndex) }
        }
    }

    /// What a pair of markers means, by the number of `*` in each.
    private static let emphasis: [MarkdownStyle] = [[], .italic, .bold, [.bold, .italic]]

    private static func canClose(_ run: Substring, in line: String) -> Bool {
        line[..<run.startIndex].last?.isWhitespace == false
    }

    /// Equal runs pair up. A run of three is also a run of one next to a run of two, but a run of two is never split:
    /// `**bold*` stays plain while its last `*` is being typed.
    private static func isPair(_ opener: Substring, _ closer: Substring) -> Bool {
        guard !opener.isEmpty, !closer.isEmpty else { return false }
        return opener.count == closer.count || max(opener.count, closer.count) == 3
    }

    private static func canOpen(_ run: Substring, in line: String) -> Bool {
        line[run.endIndex...].first?.isWhitespace == false
    }
}

/// The style of every UTF-16 unit of a line. Styles that overlap add up.
private struct LineStyles {
    private let line: String
    private var styles: [MarkdownStyle]

    init(_ line: String) {
        self.line = line
        styles = Array(repeating: [], count: line.utf16.count)
    }

    /// Styles `range`, whose first and last `markerLength` characters are the markers.
    mutating func add(_ style: MarkdownStyle, to range: Range<String.Index>, markerLength: Int) {
        add(style, to: range)
        add(.marker, to: range.lowerBound ..< line.index(range.lowerBound, offsetBy: markerLength))
        add(.marker, to: line.index(range.upperBound, offsetBy: -markerLength) ..< range.upperBound)
    }

    mutating func add(_ style: MarkdownStyle, to range: Range<String.Index>) {
        let units = NSRange(range, in: line)
        for unit in units.location ..< NSMaxRange(units) {
            styles[unit].formUnion(style)
        }
    }

    /// Neighbors with the same style joined, plain text left out.
    var spans: [MarkdownSpan] {
        var spans: [MarkdownSpan] = []
        var start = 0
        while start < styles.count {
            let end = styles[start...].firstIndex { $0 != styles[start] } ?? styles.count
            if !styles[start].isEmpty {
                spans.append(MarkdownSpan(range: NSRange(location: start, length: end - start), style: styles[start]))
            }
            start = end
        }
        return spans
    }
}
