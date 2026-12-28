import SwiftUI

#if os(macOS)
    import AppKit

    /// The note's text view: takes keyboard focus as soon as it is attached to a window (whenever SwiftUI does that)
    /// and draws the placeholder while the page is empty, so it lines up with the real text.
    final class NoteTextView: NSTextView {
        var isShowingPlaceholder: Bool {
            string.isEmpty && !hasMarkedText()
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.window?.makeFirstResponder(self)
            }
        }

        override func draw(_ dirtyRect: NSRect) {
            super.draw(dirtyRect)
            guard isShowingPlaceholder else { return }
            let padding = textContainer?.lineFragmentPadding ?? 0
            let origin = textContainerOrigin
            let text = NSAttributedString(string: NoteTypography.placeholder,
                                          attributes: NoteTypography.attributes(color: Theme.placeholder))
            text.draw(in: NSRect(x: origin.x + padding, y: origin.y,
                                 width: max(0, bounds.width - 2 * (origin.x + padding)), height: bounds.height))
        }

        override func didChangeText() {
            super.didChangeText()
            needsDisplay = true
        }

        /// The full-width band of lines the ranges touch, at full line height. A selection is highlighted over the
        /// whole (taller than the glyphs) line, so repainting only the glyph area leaves stray edges of old ones.
        func selectionBand(of ranges: [NSValue]) -> NSRect {
            guard let layout = layoutManager else { return .zero }
            var band = NSRect.null
            for value in ranges {
                let glyphs = layout.glyphRange(forCharacterRange: value.rangeValue, actualCharacterRange: nil)
                let first = layout.lineFragmentRect(forGlyphAt: glyphs.location, effectiveRange: nil)
                let last = layout.lineFragmentRect(forGlyphAt: max(glyphs.location, NSMaxRange(glyphs) - 1),
                                                   effectiveRange: nil)
                band = band.union(first).union(last)
            }
            guard !band.isNull else { return .zero }
            return NSRect(x: 0, y: band.minY + textContainerOrigin.y, width: bounds.width, height: band.height)
                .insetBy(dx: 0, dy: -2)
        }

        override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
            let before = selectionBand(of: selectedRanges)
            super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
            setNeedsDisplay(before.union(selectionBand(of: ranges)))
        }

        /// The line is taller than the font, so the caret is cut down to the font's height, centered.
        override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) {
            super.drawInsertionPoint(in: NoteTypography.caretRect(in: rect), color: color, turnedOn: flag)
        }
    }

    /// The SwiftUI face of the note text view: shows `text` in a `NoteTextView` with the note typography and writes
    /// every edit, undo included, back to the binding. It owns no text of its own.
    struct NoteEditor: NSViewRepresentable {
        @Binding var text: String

        func makeCoordinator() -> Coordinator {
            Coordinator(text: $text)
        }

        func makeNSView(context: Context) -> NSScrollView {
            let scrollView = NoteTextView.scrollableTextView()
            scrollView.hasHorizontalScroller = false
            scrollView.drawsBackground = false

            guard let textView = scrollView.documentView as? NSTextView else {
                return scrollView
            }
            setupEditorView(textView, context)
            return scrollView
        }

        fileprivate func setupEditorView(_ textView: NSTextView, _ context: NoteEditor.Context) {
            textView.delegate = context.coordinator
            context.coordinator.textView = textView
            textView.drawsBackground = false
            textView.string = text
            // Storage-level observation also sees undo and redo, which never call textDidChange.
            textView.textStorage?.delegate = context.coordinator
            textView.isEditable = true
            textView.isRichText = false
            textView.allowsUndo = true
            textView.textContainer?.lineFragmentPadding = 0
            textView.insertionPointColor = Theme.noteText
            textView.selectedTextAttributes = [.backgroundColor: Theme.noteSelection]
            textView.setAccessibilityPlaceholderValue(NoteTypography.placeholder)
            textView.setAccessibilityIdentifier("note-editor")
            applyTypography(to: textView)
        }

        /// Gives all text, and whatever is typed next, the note typography.
        private func applyTypography(to textView: NSTextView) {
            let attributes = NoteTypography.attributes()
            textView.font = NoteTypography.font
            textView.typingAttributes = attributes
            textView.defaultParagraphStyle = attributes[.paragraphStyle] as? NSParagraphStyle
            guard let storage = textView.textStorage else { return }
            MarkdownStyler.style(storage, linesIn: NSRange(location: 0, length: storage.length))
        }

        func updateNSView(_ nsView: NSScrollView, context: Context) {
            context.coordinator.text = $text
            guard let textView = nsView.documentView as? NSTextView, textView.string != text else { return }
            textView.string = text
            applyTypography(to: textView)
        }

        /// Carries edits from the text storage to the binding and supplies the editor's own undo manager.
        final class Coordinator: NSObject, NSTextStorageDelegate, NSTextViewDelegate {
            var text: Binding<String>
            weak var textView: NSTextView?
            /// Per-editor undo history. The window's shared manager would keep actions targeting a text view that
            /// was already replaced (a new one is created per day), and undoing them crashes.
            private let editorUndoManager = UndoManager()

            init(text: Binding<String>) {
                self.text = text
            }

            func undoManager(for _: NSTextView) -> UndoManager? {
                editorUndoManager
            }

            func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
                             range editedRange: NSRange, changeInLength _: Int) {
                guard editedMask.contains(.editedCharacters) else { return }
                if textView?.hasMarkedText() != true {
                    MarkdownStyler.style(textStorage, linesIn: editedRange)
                }
                guard text.wrappedValue != textStorage.string else { return }
                text.wrappedValue = textStorage.string
            }
        }
    }
#else
    import UIKit

    /// The note's text view: takes keyboard focus as soon as it is attached to a window (whenever SwiftUI does that),
    /// carries the note typography (also after a Dynamic Type change), restyles the lines of every edit and shows the
    /// placeholder while empty.
    final class NoteTextView: UITextView, NSTextStorageDelegate {
        private let placeholderLabel = UILabel()
        /// What was left unstyled because an input method was still composing.
        private var unstyledComposition: NSRange?

        var isShowingPlaceholder: Bool {
            !placeholderLabel.isHidden
        }

        override init(frame: CGRect, textContainer: NSTextContainer?) {
            super.init(frame: frame, textContainer: textContainer)
            backgroundColor = .clear
            allowsEditingTextAttributes = false
            alwaysBounceVertical = true
            self.textContainer.lineFragmentPadding = 0
            textContainerInset = .zero
            tintColor = Theme.noteText
            accessibilityIdentifier = "note-editor"
            placeholderLabel.numberOfLines = 0
            placeholderLabel.accessibilityElementsHidden = true
            addSubview(placeholderLabel)
            textStorage.delegate = self
            applyTypography()
            NotificationCenter.default.addObserver(self, selector: #selector(contentChanged),
                                                   name: UITextView.textDidChangeNotification, object: self)
            registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (view: NoteTextView, _) in
                view.applyTypography()
            }
        }

        @available(*, unavailable)
        required init?(coder _: NSCoder) {
            fatalError("init(coder:) is not supported")
        }

        override func caretRect(for position: UITextPosition) -> CGRect {
            NoteTypography.caretRect(in: super.caretRect(for: position))
        }

        override var text: String! {
            didSet { applyTypography() }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            DispatchQueue.main.async { [weak self] in
                self?.becomeFirstResponder()
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            let size = placeholderLabel.sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude))
            placeholderLabel.frame = CGRect(x: 0, y: 0, width: bounds.width, height: size.height)
        }

        func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorage.EditActions,
                         range editedRange: NSRange, changeInLength _: Int) {
            guard editedMask.contains(.editedCharacters) else { return }
            guard markedTextRange == nil else {
                unstyledComposition = unstyledComposition.map { NSUnionRange($0, editedRange) } ?? editedRange
                return
            }
            MarkdownStyler.style(textStorage, linesIn: editedRange)
        }

        override func unmarkText() {
            super.unmarkText()
            styleEndedComposition()
        }

        /// The last edit of a composition may arrive while its text still counts as marked, so its lines are styled
        /// here. The caret may have moved on and the text may have become shorter by then.
        private func styleEndedComposition() {
            guard let range = unstyledComposition, markedTextRange == nil else { return }
            unstyledComposition = nil
            let start = min(range.location, textStorage.length)
            let end = min(NSMaxRange(range), textStorage.length)
            MarkdownStyler.style(textStorage, linesIn: NSRange(location: start, length: end - start))
        }

        @objc private func contentChanged() {
            placeholderLabel.isHidden = !text.isEmpty
            styleEndedComposition()
        }

        /// Gives all text, and whatever is typed next, the note typography.
        func applyTypography() {
            typingAttributes = NoteTypography.attributes()
            if markedTextRange == nil {
                MarkdownStyler.style(textStorage, linesIn: NSRange(location: 0, length: textStorage.length))
            } else {
                // Everything, however long the text is when the composition ends.
                unstyledComposition = NSRange(location: 0, length: .max)
            }
            placeholderLabel.attributedText = NSAttributedString(
                string: NoteTypography.placeholder,
                attributes: NoteTypography.attributes(color: Theme.placeholder)
            )
            placeholderLabel.isHidden = !text.isEmpty
            setNeedsLayout()
        }
    }

    /// The SwiftUI face of the note text view: shows `text` in a `NoteTextView` with the note typography and writes
    /// every edit, undo included, back to the binding. It owns no text of its own.
    struct NoteEditor: UIViewRepresentable {
        @Binding var text: String

        func makeCoordinator() -> Coordinator {
            Coordinator(text: $text)
        }

        func makeUIView(context: Context) -> UITextView {
            let textView = NoteTextView()
            textView.delegate = context.coordinator
            textView.isEditable = true
            textView.text = text
            return textView
        }

        func updateUIView(_ uiView: UITextView, context: Context) {
            context.coordinator.text = $text
            if uiView.text != text { uiView.text = text }
        }

        /// Carries edits from the text view to the binding.
        final class Coordinator: NSObject, UITextViewDelegate {
            var text: Binding<String>

            init(text: Binding<String>) {
                self.text = text
            }

            func textViewDidChange(_ textView: UITextView) {
                text.wrappedValue = textView.text
            }
        }
    }
#endif
