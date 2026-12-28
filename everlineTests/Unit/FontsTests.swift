import AppKit
@testable import everline
import XCTest

final class FontsTests: XCTestCase {
    override func setUp() {
        Fonts.register()
    }

    func testTheBundledFontsLoad() {
        let noteFonts = [[], .bold, .italic, [.bold, .italic]].map(NoteTypography.fontName(for:))
        for name in ["Manrope-Regular", "Manrope-Medium", "Manrope-SemiBold"] + noteFonts {
            XCTAssertNotNil(NSFont(name: name, size: 16), "\(name) is not available")
        }
    }
}
