@testable import everline
import XCTest

final class MarkdownScannerTests: XCTestCase {
    func testHeading() {
        XCTAssertEqual(MarkdownScanner.spans(in: "## Plan"), [
            span(0, 2, [.bold, .marker]),
            span(2, 5, .bold)
        ])
    }

    private func span(_ location: Int, _ length: Int, _ style: MarkdownStyle) -> MarkdownSpan {
        MarkdownSpan(range: NSRange(location: location, length: length), style: style)
    }

    func testSevenMarksArePlain() {
        assertPlain("####### Plan")
    }

    private func assertPlain(_ line: String, file: StaticString = #filePath, sourceLine: UInt = #line) {
        XCTAssertEqual(MarkdownScanner.spans(in: line), [], file: file, line: sourceLine)
    }

    func testTagIsPlain() {
        assertPlain("#tag")
        assertPlain("#")
    }

    func testIndentedMarksArePlain() {
        assertPlain(" # Plan")
    }

    func testCode() {
        XCTAssertEqual(MarkdownScanner.spans(in: "run `ls` now"), [
            span(4, 1, [.code, .marker]),
            span(5, 2, .code),
            span(7, 1, [.code, .marker])
        ])
    }

    func testItalic() {
        XCTAssertEqual(MarkdownScanner.spans(in: "so *very* good"), [
            span(3, 1, [.italic, .marker]),
            span(4, 4, .italic),
            span(8, 1, [.italic, .marker])
        ])
    }

    func testBold() {
        XCTAssertEqual(MarkdownScanner.spans(in: "ask **Dana**"), [
            span(4, 2, [.bold, .marker]),
            span(6, 4, .bold),
            span(10, 2, [.bold, .marker])
        ])
    }

    func testBoldItalic() {
        XCTAssertEqual(MarkdownScanner.spans(in: "***now***"), [
            span(0, 3, [.bold, .italic, .marker]),
            span(3, 3, [.bold, .italic]),
            span(6, 3, [.bold, .italic, .marker])
        ])
    }

    func testUnfinishedBoldIsPlain() {
        assertPlain("**bold*")
    }

    func testSpacedStarsArePlain() {
        assertPlain("2 * 3 * 4")
    }

    func testStarsInCodeArePlain() {
        XCTAssertEqual(MarkdownScanner.spans(in: "`2*3*4`"), [
            span(0, 1, [.code, .marker]),
            span(1, 5, .code),
            span(6, 1, [.code, .marker])
        ])
    }

    func testUnclosedBoldInsideItalic() {
        XCTAssertEqual(MarkdownScanner.spans(in: "*a **b*"), [
            span(0, 1, [.italic, .marker]),
            span(1, 5, .italic),
            span(6, 1, [.italic, .marker])
        ])
    }

    func testItalicAtTheEndOfBold() {
        XCTAssertEqual(MarkdownScanner.spans(in: "**a *b***"), [
            span(0, 2, [.bold, .marker]),
            span(2, 2, .bold),
            span(4, 1, [.bold, .italic, .marker]),
            span(5, 1, [.bold, .italic]),
            span(6, 1, [.bold, .italic, .marker]),
            span(7, 2, [.bold, .marker])
        ])
    }

    func testItalicAtTheStartOfBold() {
        XCTAssertEqual(MarkdownScanner.spans(in: "***a* b**"), [
            span(0, 2, [.bold, .marker]),
            span(2, 1, [.bold, .italic, .marker]),
            span(3, 1, [.bold, .italic]),
            span(4, 1, [.bold, .italic, .marker]),
            span(5, 2, .bold),
            span(7, 2, [.bold, .marker])
        ])
    }

    func testFourStarsArePlain() {
        assertPlain("****a****")
    }

    func testEmptyCodeIsPlain() {
        assertPlain("``x`")
    }
}
