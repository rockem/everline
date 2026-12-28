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

    func testIndentedMarksArePlain() {
        assertPlain(" # Plan")
    }
}
