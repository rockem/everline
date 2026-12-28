import AppKit
@testable import everline
import SwiftUI
import XCTest

/// Hosts a `NoteEditor` bound to `box` in a real window.
@MainActor
class NoteEditorTestCase: XCTestCase {
    final class Box {
        var text: String

        init(_ text: String) {
            self.text = text
        }

        var binding: Binding<String> {
            Binding(get: { self.text }, set: { self.text = $0 })
        }
    }

    let box = Box("")
    var hosted: HostedView<NoteEditor>!

    override func tearDown() {
        hosted?.close()
        hosted = nil
    }

    func host() -> NSTextView {
        hosted = HostedView(NoteEditor(text: box.binding))
        hosted.settle()
        return hosted.find(NSTextView.self)!
    }

    func type(_ text: String, into textView: NSTextView) {
        textView.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        hosted.settle()
    }
}
